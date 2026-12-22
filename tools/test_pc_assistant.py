import base64
import json
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from unittest.mock import patch

import pc_assistant
import warehouse_server as server

PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")


class LocalTools(unittest.TestCase):
    def test_product_actions_are_scoped_to_the_selected_branch(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = pc_assistant.ProductWorkspace()

            def call(branch, action, **fields):
                data = json.dumps({"action": action, **fields}).encode()
                return app.product_action("http://127.0.0.1:8781", Path(tmp), branch,
                                          data, "application/json")

            try:
                with self.assertRaises(ValueError):
                    call("../other", "products")
                fields = call("A", "labelFields", text=(
                    "Барааны нэр: Хэвний халбага\nБрэнд: Dental\n"
                    "REF: DT-91\nLOT: LOT-55\nEXP: 2029-12-01\nBarcode: 012345678905"
                ))
                self.assertEqual(fields["ref"], "DT-91")
                self.assertEqual(fields["title"], "Хэвний халбага")
                self.assertEqual(fields["barcode"], "012345678905")
                photo = app.product_action("http://127.0.0.1:8781", Path(tmp), "A",
                                           PNG, "image/png")["file"]
                item = {key: fields[key] for key in ("title", "brand", "ref", "barcode")}
                first = call("A", "save", **item, photoFiles=[photo])["id"]
                records = call("A", "products")["records"]
                self.assertEqual([row["id"] for row in records], [first])
                self.assertNotIn("images", records[0])
                self.assertEqual(call("B", "products")["records"], [])
                with self.assertRaises(ValueError):
                    call("B", "draft", id=first)
                with self.assertRaises(RuntimeError):
                    call("B", "save", **item, photoFiles=[photo])
                second = call("B", "save", **item)["id"]
                self.assertNotEqual(first, second)
                draft = call("A", "draft", id=first)
                self.assertEqual(base64.b64decode(draft["images"][photo]), PNG)
                revision = draft["revision"]
                with self.assertRaises(RuntimeError):
                    call("A", "markRegistered", id=first, revision=revision-1, productId="p-99")
                self.assertTrue(call("A", "markRegistered", id=first, revision=revision,
                                     productId="p-99")["ok"])
                self.assertEqual(call("A", "products")["records"], [])
                with self.assertRaises(ValueError):
                    call("A", "draft", id=first)
                self.assertEqual(call("B", "draft", id=second)["id"], second)
                self.assertEqual(call("", "products")["records"], [])
            finally:
                app.close()

    def test_approved_product_export_keeps_both_languages_and_correct_branch(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = pc_assistant.ProductWorkspace()
            self.addCleanup(app.close)

            def call(branch, action, **fields):
                payload = json.dumps({"action": action, **fields}).encode()
                return app.product_action("http://127.0.0.1:8781", Path(tmp), branch,
                                          payload, "application/json")

            reviewed = dict(title="Cement", ref="C-17", source="Cement for mixing",
                            mnName="Цемент", mn="Зуурах цемент", en="Mixing cement",
                            productId="p-17", confirmed=True)
            try:
                call("C", "save", title="Draft only")
                with self.assertRaises(ValueError):
                    call("", "approveRegistered", **reviewed)
                with self.assertRaises(RuntimeError):
                    call("C", "approveRegistered", **{**reviewed, "confirmed":False})
                self.assertEqual(call("C", "products")["approved"], 0)
                first = call("C", "approveRegistered", **reviewed)
                reviewed["en"] = "Cement for mixing"
                updated = call("C", "approveRegistered", **reviewed)
                self.assertEqual(updated["id"], first["id"])
                summary = call("C", "products")
                self.assertEqual(summary["approved"], 1)
                self.assertEqual([x["title"] for x in summary["records"]], ["Draft only"])
                lines = (app.data / "Approved-training.jsonl").read_text(encoding="utf-8").splitlines()
                self.assertEqual(len(lines), 1)
                answer = json.loads(json.loads(lines[0])["messages"][-1]["content"])
                for key in ("en","mn","mnName"):
                    self.assertEqual(answer[key], reviewed[key])
                self.assertEqual(call("O", "products")["approved"], 0)
                self.assertEqual(call("C", "products")["approved"], 1)
            finally:
                app.close()

    def test_local_boundary(self):
        address = server.ThreadingHTTPServer(("127.0.0.1",0), server.Warehouse)
        self.addCleanup(address.server_close)
        threading.Thread(target=address.serve_forever,daemon=True).start()
        self.addCleanup(address.shutdown)
        parent = "http://127.0.0.1:"+str(address.server_port)
        headers = {"Origin":parent, "X-Warehouse-PC":"1"}
        with patch.object(pc_assistant.workspace,"open",return_value="http://127.0.0.1:12345") as start:
            for extra in ({"Origin":"https://example.org"}, {"X-Warehouse-PC":""},
                          {"X-Forwarded-For":"127.0.0.1"}, {"Sec-Fetch-Site":"cross-site"}):
                req = urllib.request.Request(parent+"/warehouse-pc",headers={**headers,**extra},method="POST")
                with self.assertRaises(urllib.error.HTTPError) as caught:
                    urllib.request.urlopen(req,timeout=6)
                self.assertEqual(caught.exception.code,403)
            start.assert_not_called()
            req = urllib.request.Request(parent+"/warehouse-pc",headers=headers,method="POST")
            with urllib.request.urlopen(req,timeout=6) as resp:
                self.assertEqual(json.load(resp),{"origin":"http://127.0.0.1:12345"})
            start.assert_called_once()

    def test_offline_draft_to_product_and_restart(self):
        parent = "http://127.0.0.1:8781"
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            app = pc_assistant.ProductWorkspace()
            try:
                origin = app.open(parent, home)
                self.assertEqual(app.open(parent, home),origin)
                with urllib.request.urlopen(origin+"/api/state", timeout=6) as response:
                    state=json.load(response)
                self.assertFalse(state["pc"]["ai"])
                self.assertFalse(state["pc"]["internet"])
                def post(data,route="/api",kind="application/json"):
                    req = urllib.request.Request(origin+route,headers={
                        "Origin":origin,"Content-Type":kind,"X-Local-Token":state["token"]},
                        data=data if isinstance(data,bytes) else json.dumps(data).encode())
                    with urllib.request.urlopen(req,timeout=8) as resp:
                        return json.load(resp)
                photo=post(PNG,"/api/photo","image/png")["file"]
                item=post({"action":"save","title":"Tray","ref":"REF-1","brand":"Dental",
                           "source":"do not send","photoFiles":[photo],
                           "variants":[{"barCode":"001","photoFile":photo},{"barCode":"002"}]})
                key=item["id"]
                draft=app.draft(key)
                self.assertEqual(draft["source"],"do not send")
                self.assertNotIn("token",draft)
                self.assertEqual(draft["cover"],photo)
                self.assertEqual(base64.b64decode(draft["images"][photo]),PNG)
                self.assertEqual(draft["variants"][1]["barCode"],"002")
                proc=app.process
                app.close()
                self.assertIsNotNone(proc.poll())
                app.open(parent,home)
                self.assertEqual(app.draft(key),draft)
                with self.assertRaises(ValueError):
                    app.draft("../no")
                (app.data/"Photos"/photo).write_bytes(b"changed")
                self.assertTrue(app.draft(key)["photoWarning"])
                (app.data/"Warehouse-links.json").write_text(json.dumps({"links":{key:{"productId":"done"}}}))
                with self.assertRaises(ValueError):
                    app.draft(key)
            finally:
                app.close()
