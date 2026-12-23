"""Exercise the extracted Warehouse service under its own Python runtime on Windows."""
from pathlib import Path
import json
import sys
import urllib.error
import urllib.request

root = Path(__file__).resolve().parents[2]
directory = Path(sys.argv[1])
sys.path.insert(0, str(directory/"tools"))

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
