"""Local-only product workspace. No warehouse credentials enter the child process."""
import atexit
import urllib.error
import urllib.request
import base64
import json
import hashlib
import os
import re
import shutil
import subprocess
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "assistant"


def node_binary():
    bundled = APP / "node.exe"
    if os.name == "nt" and bundled.is_file():
        return str(bundled)
    for path in [os.environ.get("OY_NODE"),
                 Path.home()/".cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node",
                 "/opt/homebrew/opt/node@24/bin/node", shutil.which("node")]:
        if path and Path(path).is_absolute() and Path(path).is_file():
            version = subprocess.run([str(path), "--version"], capture_output=True,
                                     timeout=5, text=True, check=True).stdout.strip()
            if re.match(r"^v\d+\.\d+\.", version) and tuple(map(int,version[1:].split(".")[:2])) >= (24,2):
                return str(path)
    raise RuntimeError("Warehouse AI requires Node.js 24.2+.")


class ProductWorkspace:
    def __init__(self):
        self.lock = threading.RLock()
        self.process = self.url = self.parent = None
        self.data = None

    def _stop(self):
        p = self.process
        self.process = self.url = None
        if p is not None:
            if p.stdin:
                p.stdin.close()
            try:
                p.wait(6)
            except subprocess.TimeoutExpired:
                p.terminate()
                p.wait(4)
            p.stdout.close()

    def close(self):
        with self.lock:
            self._stop()

    def open(self, parent, home, branch=""):
        with self.lock:
            folder = home / "Product-data"
            if branch:
                if not re.fullmatch(r"[a-zA-Z0-9_.-]{1,128}", branch):
                    raise ValueError("Invalid branch")
                # Old, unassigned offline drafts never silently become branch stock.
                folder = home / "branches" / hashlib.sha256(branch.encode()).hexdigest()[:24] / "Product-data"
            if self.process and self.process.poll() is None:
                if self.parent == parent and self.data == folder:
                    return self.url
                self._request("/api", {"action":"checkIdle"})
            self._stop()
            self.data = folder
            self._token = None
            self.data.mkdir(mode=0o700, parents=True, exist_ok=True)
            self.parent = parent
            env = dict(os.environ, OY_DESKTOP_HOST="1", OY_WAREHOUSE_PORT="0",
                       OY_DESKTOP_DATA=str(self.data), OY_PC_DATA=str(home),
                       OY_WAREHOUSE_PARENT=parent)
            for key in ("MOONSHOT_API_KEY", "WAREHOUSE_ADMIN_IDS", "NODE_OPTIONS", "NODE_PATH"):
                env.pop(key, None)
            node = node_binary()
            env["PATH"] = str(Path(node).parent) + os.pathsep + env.get("PATH", "")
            if os.name == "nt":
                for key in ("TEMP", "TMP"):
                    if key in env:
                        env[key] = str(Path(env[key]).resolve())
            elif env.get("TMPDIR"):
                env["TMPDIR"] = str(Path(env["TMPDIR"]).resolve())
            self.process = proc = subprocess.Popen(
                [node, str(APP / "warehouse.mjs")], cwd=APP, env=env,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            ready = threading.Event()
            address = []

            def listen():
                try:
                    for line in proc.stdout:
                        found = re.fullmatch(rb"OY-WAREHOUSE-READY (\d+)", line.strip())
                        if found and not address:
                            address.append("http://127.0.0.1:" + found[1].decode("ascii"))
                            ready.set()
                finally:
                    ready.set()
            threading.Thread(target=listen, daemon=True).start()
            if not ready.wait(35) or not address or proc.poll() is not None:
                self._stop()
                raise RuntimeError("Warehouse AI could not start. Check local storage and Node.js.")
            self.url = address[0]
            return self.url

    def _request(self, route, payload=None, kind="application/json"):
        # Only the fixed child address and a short list of endpoints are used.
        # Do not inherit a corporate HTTP proxy for loopback product photos.
        headers = {"Origin": self.url}
        data = None
        if payload is not None:
            if not self._token:
                self._token = self._request("/api/state")["token"]
            headers.update({"Content-Type":kind, "X-Local-Token":self._token})
            data = payload if isinstance(payload,bytes) else json.dumps(payload,ensure_ascii=False).encode()
        req = urllib.request.Request(self.url+route,headers=headers,data=data)
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        try:
            with opener.open(req,timeout=125) as response:
                return json.load(response)
        except urllib.error.HTTPError as exc:
            error = json.load(exc).get("error")
            raise RuntimeError(error or "Local product action failed.") from exc

    def product_action(self,parent,home,branch,body,kind):
        with self.lock:
            address = self.open(parent,home,branch)
            if kind in ("image/jpeg","image/png","image/webp"):
                return self._request("/api/photo",body,kind)
            if not body:
                return {"origin":address}
            request = json.loads(body)
            if not isinstance(request,dict):
                raise ValueError()
            action = request.get("action")
            if action == "products":
                state = self._request("/api/state")
                self._token = state["token"]
                records = [{k:r[k] for k in ("id","title","ref","mnName","brand","barcode","variants","approved","updated") if k in r}
                           for r in state["records"] if not r.get("example") and not r.get("warehouseProductId")]
                for item in records:
                    item["codes"] = [v.get("barCode","") for v in item.pop("variants",[])]
                return {"pc":state["pc"],"records":records,"pdf":state.get("pdfAvailable",False),
                        "approved":sum(1 for record in state["records"] if record.get("approved") and not record.get("example"))}
            if action == "draft":
                return self.draft(request.get("id",""))
            if action not in ("save","approve","approveRegistered","translate","readLabel","labelFields","quality","pcSettings","markRegistered"):
                raise ValueError("Invalid product action")
            if action == "approveRegistered" and not branch:
                raise ValueError("A registered product requires a branch.")
            return self._request("/api",request)

    def draft(self, key):
        if not self.data or not re.fullmatch(r"[a-zA-Z0-9_-]{1,96}", key):
            raise ValueError()
        records = json.loads((self.data / "Products.json").read_text(encoding="utf-8"))["records"]
        record = next((r for r in records if r.get("id") == key), None)
        if not record or record.get("example") or record.get("warehouseProductId"):
            raise ValueError()
        ledger = self.data / "Warehouse-links.json"
        if ledger.is_file():
            link = json.loads(ledger.read_text(encoding="utf-8"))["links"].get(key, {})
            if any(link.get(field) for field in ("complete", "productId", "uncertain")):
                raise ValueError()
        # Export product fields only. The receiving ledger and authentication
        # state are never part of a draft.
        values = {k:record[k] for k in ("id", "revision", "approved", "source", "url", "title", "ref", "brand", "category", "mnName",
                  "categoryCode", "supplierCode", "mn", "en", "barcode", "variants", "dimensions", "packaging") if k in record}
        values["images"] = {}
        photos = [p.get("file","") for p in record.get("photos",[])]
        values["photoFiles"] = photos
        if photos:
            values["cover"] = photos[0]
        needed = {v.get("photoFile") for v in record.get("variants",[])}
        total = 0
        for index, name in enumerate(photos):
            if index and name not in needed:
                continue
            if not re.fullmatch(r"[0-9a-f]{64}\.(?:jpg|png|webp)",name):
                continue
            path = self.data / "Photos" / name
            if (not path.is_file() or path.is_symlink() or path.parent.is_symlink()
                    or path.stat().st_size > 8000000):
                values["photoWarning"] = True
                continue
            total += path.stat().st_size
            if total > 32000000:
                values["photoWarning"] = True
                break
            data = path.read_bytes()
            if hashlib.sha256(data).hexdigest() != name.split(".")[0]:
                values["photoWarning"] = True
                continue
            values["images"][name] = base64.b64encode(data).decode("ascii")
        return values


workspace = ProductWorkspace()
atexit.register(workspace.close)
