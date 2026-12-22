"""Check the actual PE, archive and local server without a live Oyudent login."""
from pathlib import Path
from tempfile import TemporaryDirectory
import io
import json
import struct
import sys
import urllib.error
import urllib.request
import zipfile

root = Path(__file__).resolve().parents[2]
data = Path(sys.argv[1]).read_bytes()
pe = struct.unpack_from("<I",data,60)[0]
assert data[:2] == b"MZ" and data[pe:pe+4] == b"PE\0\0"
assert struct.unpack_from("<H",data,pe+4)[0] == 0x8664
assert struct.unpack_from("<H",data,pe+24+68)[0] == 2
assert "Oyudent Warehouse".encode("utf-16le") in data
end = data.index(b"PK\x05\x06",data.index(b"PK\x01\x02",data.index(b"tools/python.exe")))
size, offset = struct.unpack_from("<II",data,end+12)
start = end-size-offset
assert data[start:start+4] == b"PK\x03\x04"
with TemporaryDirectory() as tmp:
    directory = Path(tmp)
    with zipfile.ZipFile(io.BytesIO(data[start:end+22])) as files:
        assert files.testzip() is None
        meta=json.loads(files.read("build/web/version.json"))
        version=meta["version"]
        build=int(meta["build_number"])
        assert Path(sys.argv[1]).name == f"Oyudent-Warehouse-{version}-Windows-x64.exe"
        assert f"version: {version}+{build}" in files.read("build/web/assets/pubspec.yaml").decode().splitlines()
        major,minor,patch=map(int,version.split("."))
        signature=struct.pack("<II",0xFEEF04BD,0x10000)
        fixed=data.index(signature)
        assert struct.unpack_from("<HHHH",data,fixed+8)==(minor,major,build,patch)
        assert struct.unpack_from("<HHHH",data,fixed+16)==(minor,major,build,patch)
        print(f"Windows file and product versions match Flutter v{version}+{build}")
        names=files.namelist()
        assert len(set(names)) == len(names)
        assert not any(n.endswith((".sqlite3",".db",".env")) for n in names)
        assert all(n.startswith(("build/web/","tools/","assistant/")) or n=="LICENSE-Go.txt" for n in names)
        for f in ("pythonw.exe","python314.dll","_ssl.pyd","_sqlite3.pyd","_ctypes.pyd"):
            assert files.read("tools/"+f).startswith(b"MZ")
        dll = files.read("tools/WebView2Loader.dll")
        assert dll.startswith(b"MZ") and b"CreateCoreWebView2EnvironmentWithOptions" in dll
        assert struct.unpack_from("<H",dll,struct.unpack_from("<I",dll,60)[0]+4)[0] == 0x8664
        assert files.read("tools/WebView2-LICENSE.txt") and files.read("tools/WebView2-NOTICE.txt")
        window = files.read("tools/desktop.py")
        assert b"os.startfile" not in window and b"webbrowser.open" not in window
        assert b"CreateCoreWebView2EnvironmentWithOptions" in window and b'"Navigate"' in window
        print("WebView2 desktop host and x64 loader verified.")
        for src in (root/"tools/pc_assistant.py",root/"tools/box_inbox.py", root/"tools/warehouse_server.py",root/"tools/windows/desktop.py"):
            assert files.read("tools/"+src.name)==src.read_bytes()
        for n in names:
            if n.startswith("build/web/"):
                assert files.read(n)==(root/n).read_bytes()
        assert files.read("assistant/node.exe").startswith(b"MZ")
        assert files.read("assistant/LICENSE")
        expected = set()
        for pattern in ("*.mjs", "*.py", "public/*.js", "public/*.css", "public/*.html"):
            for src in (root/"assistant").glob(pattern):
                key = src.relative_to(root).as_posix()
                expected.add(key)
                assert files.read(key)==src.read_bytes()
        assert not any("receiving." in key for key in expected)
        assert {n for n in names if n.startswith("assistant/")} == expected | {"assistant/node.exe","assistant/LICENSE"}
        files.extractall(directory)
        print(len(names),"files checked. x64 GUI and application data verified.")
    sys.path.insert(0,str(directory/"tools"))
    import desktop
    server = desktop.serve(directory/"profile",0)
    address="http://127.0.0.1:"+str(server.server_port)
    try:
        for name,kind in (("index.html","text/html"),("main.dart.js","text/javascript"),
                         ("box_photos.js","text/javascript"),("canvaskit/canvaskit.wasm","application/wasm")):
            with urllib.request.urlopen(address+"/"+name,timeout=8) as response:
                assert response.headers.get_content_type()==kind
                assert response.read()==(root/"build/web"/name).read_bytes()
        for route,code in (("/warehouse-api/box-requests",403),("/tools/desktop.py",404),
                           ("/profile/data/counts.sqlite3",404)):
            try:
                urllib.request.urlopen(address+route,timeout=5)
                raise AssertionError(route)
            except urllib.error.HTTPError as error:
                assert error.code==code
        assert (directory/"profile/data/counts.sqlite3").is_file()
        request = urllib.request.Request(address+"/warehouse-pc",method="POST",
            headers={"Origin":address, "X-Warehouse-PC":"1"})
        with urllib.request.urlopen(request,timeout=42) as response:
            origin=json.load(response)["origin"]
        assert origin.startswith("http://127.0.0.1:")
        with urllib.request.urlopen(origin+"/api/state",timeout=6) as response:
            state=json.load(response)
            assert state["pc"]["ai"] is False and state["pc"]["internet"] is False
            assert not state["records"]
        for name in ("pc.js","pc.css","app.js","label-data.js"):
            with urllib.request.urlopen(origin+"/"+name,timeout=5) as response:
                assert "frame-ancestors "+address in response.headers["Content-Security-Policy"]
                assert response.read() == (root/"assistant/public"/("warehouse.js" if name=="app.js" else name)).read_bytes()
        print("Local assistant startup, embedded UI and default offline settings passed.")
        print("Packaged server, browser assets, access controls and separate storage passed.")
    finally:
        desktop.host.pc_assistant.workspace.close()
        server.shutdown()
        server.server_close()
