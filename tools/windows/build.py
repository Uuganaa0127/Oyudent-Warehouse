"""Build one Windows x64 EXE from a Flutter web release and official embedded CPython."""
import argparse
import ast
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import zipfile
import zlib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
# python-3.14.11-embed-amd64.zip, published at python.org/downloads/release/python-31411/
RUNTIME_HASH = "52b9775fe08eb7344068fb2ea161482cd78fdccbbe921603271cd60aaaec5964"


# Microsoft.Web.WebView2 1.0.3650.58 from NuGet.
WEBVIEW_HASH = "911a472128c82ac8baa0c486c23342cc9dd6e7dc50d754e676726642ca065c60"


def check_sdk(sdk):
    # Derive the actual ABI layout from the header distributed with the loader.
    header = sdk.read("build/native/include/WebView2.h").decode("utf-8-sig")
    module = ast.parse((HERE/"desktop.py").read_text(encoding="utf-8"))
    definitions = {node.targets[0].id: ast.literal_eval(node.value)
                   for node in module.body if isinstance(node, ast.Assign)
                   and node.targets[0].id in {"SLOTS","HANDLERS"}}
    for interface, slots in definitions["SLOTS"].items():
        vtable = header.split("typedef struct "+interface+"Vtbl",1)[1].split("END_INTERFACE",1)[0]
        names = re.findall(r"DECLSPEC_XFGVIRT\(\w+, (\w+)\)", vtable)
        for method, slot in slots.items():
            if names[slot] != method:
                raise ValueError("Unexpected WebView2 ABI for "+method)
    for handler, guid in definitions["HANDLERS"].items():
        if not re.search(r'MIDL_INTERFACE\("'+guid+r'"\)\s+'+handler+r'\s+: public IUnknown',header):
            raise ValueError("Unexpected WebView2 interface ID for "+handler)
    return sdk.read("build/native/x64/WebView2Loader.dll")


def icon():
    # Draw the app's green tile and stacked layers at each Windows icon size.
    def png(n):
        def chunk(key, body):
            return struct.pack(">I",len(body))+key+body+struct.pack(">I",zlib.crc32(key+body))
        pixels = bytearray()
        for j in range(n):
            pixels.append(0)
            for i in range(n):
                x,y = abs((i+.5)/n-.5), (j+.5)/n
                alpha = max(0,min(1,(.21-(max(0,x-.27)**2+max(0,abs(y-.5)-.27)**2)**.5)*n+.5))
                white = x < .31 and (abs(y-.405) < (.31-x)*.57 or .555 < y-x*.57 < .64)
                pixels.extend((255,255,255,round(alpha*255)) if white else (0,120,95,round(alpha*255)))
        return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",n,n,8,6,0,0,0))
                +chunk(b"IDAT",zlib.compress(bytes(pixels),9))+chunk(b"IEND",b""))
    sizes = (16,24,32,48,64,128,256)
    header = struct.pack("<HHH",0,1,len(sizes))
    data = b""
    for size in sizes:
        image = png(size)
        header += struct.pack("<BBBBHHII",size%256,size%256,0,0,1,32,len(image),6+16*len(sizes)+len(data))
        data += image
    return header+data


NODE = "node-v24.24.0-win-x64"
NODE_HASH = "97cde0e6f2bfc44422cdb37ea507ca06f257b8bd70852ee532d44684e46561fc"


def build(runtime, webview, node, output):
    if hashlib.sha256(node.read_bytes()).hexdigest() != NODE_HASH:
        raise ValueError("Unexpected Windows Node.js distribution")
    if hashlib.sha256(webview.read_bytes()).hexdigest()!=WEBVIEW_HASH:
        raise ValueError("Unexpected WebView2 SDK archive")
    if hashlib.sha256(runtime.read_bytes()).hexdigest()!=RUNTIME_HASH:
        raise ValueError("Unexpected Windows Python distribution")
    web = ROOT/"build/web"
    version = json.loads((web/"version.json").read_text())
    # Refuse to distribute a stale web build or a file the in-app checker cannot find.
    source = ROOT/"pubspec.yaml"
    match = re.search(r"^version: ([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$",
                      source.read_text(encoding="utf-8"), re.MULTILINE)
    if not match or match.groups() != (version["version"],version["build_number"]) or (
            web/"assets/pubspec.yaml").read_bytes() != source.read_bytes():
        raise ValueError("Version mismatch. Rebuild Flutter web before packaging.")
    expected = f"Oyudent-Warehouse-{match[1]}-Windows-x64.exe"
    if output.name != expected:
        raise ValueError("Use the release filename "+expected)
    for name in ("index.html","main.dart.js","flutter_bootstrap.js","box_photos.js","warehouse_pc.js","pc_count.js","canvaskit/canvaskit.wasm"):
        if not (web/name).is_file():
            raise FileNotFoundError(name)
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        ico = work/"warehouse.ico"
        ico.write_bytes(icon())
        shutil.copyfile(HERE/"launcher.go",work/"launcher.go")
        with zipfile.ZipFile(work/"warehouse.bin","w",zipfile.ZIP_DEFLATED,compresslevel=7) as out:
            def put(name,data):
                entry = zipfile.ZipInfo(name)
                entry.external_attr = 0o100600 << 16
                out.writestr(entry,data,compress_type=zipfile.ZIP_DEFLATED,compresslevel=7)
            with zipfile.ZipFile(runtime) as py:
                for name in py.namelist():
                    if not py.getinfo(name).is_dir():
                        put("tools/"+name,py.read(name))
            with zipfile.ZipFile(webview) as sdk:
                put("tools/WebView2Loader.dll",check_sdk(sdk))
                for name in ("LICENSE.txt","NOTICE.txt"):
                    put("tools/WebView2-"+name,sdk.read(name))
            with zipfile.ZipFile(node) as runtime_js:
                for name in ("node.exe", "LICENSE"):
                    put("assistant/"+name,runtime_js.read(NODE+"/"+name))
            # Never bundle Product-data, the installed model, or this PC's settings.
            app = ROOT/"assistant"
            for pattern in ("*.mjs", "*.py", "public/*.js", "public/*.css", "public/*.html"):
                for src in sorted(app.glob(pattern)):
                    if not src.is_file() or src.is_symlink():
                        raise ValueError("Unexpected assistant source file")
                    put(src.relative_to(ROOT).as_posix(), src.read_bytes())
            for source in (HERE/"desktop.py",HERE.parent/"warehouse_server.py",
                           HERE.parent/"pc_assistant.py",HERE.parent/"box_inbox.py",ico):
                put("tools/"+source.name,source.read_bytes())
            for asset in sorted(web.rglob("*")):
                if asset.is_file() and not asset.name.startswith(".") and not asset.name.endswith(".symbols"):
                    put("build/web/"+asset.relative_to(web).as_posix(),asset.read_bytes())
            goroot = subprocess.check_output(["go","env","GOROOT"],text=True).strip()
            put("LICENSE-Go.txt",(Path(goroot)/"LICENSE").read_bytes())
        ver = version["version"]+"."+version["build_number"]
        subprocess.run(["go-winres","simply","--arch","amd64","--manifest","gui",
                        "--icon","warehouse.ico","--product-name","Oyudent Warehouse",
                        "--file-description","Oyudent Warehouse","--original-filename",output.name,
                        "--product-version",ver,"--file-version",ver],cwd=work,check=True)
        env = dict(os.environ,GOOS="windows",GOARCH="amd64",CGO_ENABLED="0",GO111MODULE="off")
        subprocess.run(["go","build","-trimpath","-ldflags=-H=windowsgui -s -w",
                        "-o",str(output),"."],cwd=work,env=env,check=True)
        if (work/"warehouse.bin").read_bytes() not in output.read_bytes():
            raise RuntimeError("Embedded application failed verification")
    print(output,output.stat().st_size,hashlib.sha256(output.read_bytes()).hexdigest())


if __name__ == "__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("runtime",type=Path)
    args.add_argument("webview",type=Path)
    args.add_argument("node",type=Path)
    args.add_argument("output",type=Path)
    options=args.parse_args()
    build(options.runtime,options.webview,options.node,options.output.resolve())
