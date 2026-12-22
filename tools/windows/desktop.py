"""Small Windows control window for the bundled loopback server."""
import ctypes as c
from ctypes import wintypes as w
from contextlib import closing
import os
import json
from pathlib import Path
import socket
import sys
import threading

import box_inbox
import warehouse_server as host

TITLE = "Oyudent Warehouse"
CLASS = "OyudentWarehouseLocalControl"
OPEN = 0x8001


def serve(home, port):
    class LocalServer(host.ThreadingHTTPServer):
        allow_reuse_address = False
        def server_bind(self):
            if os.name == "nt":
                self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
            super().server_bind()

    home.mkdir(mode=0o700, parents=True, exist_ok=True)
    host.DB = home / "data" / "counts.sqlite3"
    with closing(box_inbox.connect(host.DB)):
        pass
    # Registry associations may otherwise serve scripts as text/plain.
    class AppHandler(host.Warehouse):
        extensions_map = {**host.Warehouse.extensions_map,
                          ".js":"text/javascript", ".wasm":"application/wasm",
                          ".json":"application/json", ".css":"text/css",
                          ".html":"text/html", ".ttf":"font/ttf"}

    server = LocalServer(("127.0.0.1", port), AppHandler)
    threading.Thread(target=box_inbox.run, args=(host.DB,), daemon=True).start()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def desktop(home):
    ui = c.WinDLL("user32", use_last_error=True)
    gdi = c.WinDLL("gdi32", use_last_error=True)
    kernel = c.WinDLL("kernel32", use_last_error=True)
    ptr, text, num, uint = w.HANDLE, w.LPCWSTR, c.c_int, w.UINT
    result = c.c_ssize_t
    callback = c.WINFUNCTYPE(result, ptr, uint, w.WPARAM, w.LPARAM)

    def bind(lib, name, ret, *args):
        fn = getattr(lib, name)
        fn.restype, fn.argtypes = ret, list(args)
        return fn

    find = bind(ui,"FindWindowW",ptr,text,text)
    post = bind(ui,"PostMessageW",num,ptr,uint,w.WPARAM,w.LPARAM)
    existing = find(CLASS, TITLE)
    if existing:
        post(existing, OPEN, 0, 0)
        return

    port = int(os.environ.get("WAREHOUSE_PORT", "8781"))
    server = serve(home, port)
    url = f"http://127.0.0.1:{server.server_port}/"
    try:
        bind(ui,"SetProcessDPIAware",num)()
        instance = bind(kernel,"GetModuleHandleW",ptr,text)(None)
        default = bind(ui,"DefWindowProcW",result,ptr,uint,w.WPARAM,w.LPARAM)
        show = bind(ui,"ShowWindow",num,ptr,num)
        send = bind(ui,"SendMessageW",result,ptr,uint,w.WPARAM,w.LPARAM)
        destroy = bind(ui,"DestroyWindow",num,ptr)
        quit_loop = bind(ui,"PostQuitMessage",None,num)
        message = bind(ui,"MessageBoxW",num,ptr,text,text,uint)
        create = bind(ui,"CreateWindowExW",ptr,uint,text,text,uint,num,num,num,num,ptr,ptr,ptr,ptr)
        get_size = bind(ui,"GetSystemMetrics",num,num)
        dpi = bind(ui,"GetDpiForSystem",uint)()
        def px(n):
            return round(n*dpi/96)

        class WindowClass(c.Structure):
            _fields_ = [("style",uint),("proc",callback),("classExtra",num),("windowExtra",num),
                        ("instance",ptr),("icon",ptr),("cursor",ptr),("background",ptr),
                        ("menu",text),("name",text)]

        @callback
        def events(hwnd, event, wp, lp):
            if event == OPEN or (event == 0x111 and (wp & 65535) == 101):
                try:
                    os.startfile(url)
                except OSError:
                    message(hwnd, "Open this address in your browser:\n"+url, TITLE, 0x40)
                return 0
            if event == 0x10 or (event == 0x111 and (wp & 65535) == 102):
                if message(hwnd, "Stop Warehouse on this PC? Save your work in the browser first.",
                           TITLE, 0x124) == 6:
                    destroy(hwnd)
                return 0
            if event == 2:
                quit_loop(0)
                return 0
            return default(hwnd,event,wp,lp)

        cursor = bind(ui,"LoadCursorW",ptr,ptr,ptr)(None,32512)
        load = bind(ui,"LoadImageW",ptr,ptr,text,uint,num,num,uint)
        icon = load(None,str(Path(__file__).with_name("warehouse.ico")),1,0,0,0x50)
        wc = WindowClass(0,events,0,0,instance,icon,cursor,6,None,CLASS)
        if not bind(ui,"RegisterClassW",w.ATOM,c.POINTER(WindowClass))(c.byref(wc)):
            raise c.WinError(c.get_last_error())
        width,height = px(446),px(230)
        window = create(0,CLASS,TITLE,0x00CA0000,(get_size(0)-width)//2,
                        (get_size(1)-height)//2,width,height,None,None,instance,None)
        if not window:
            raise c.WinError(c.get_last_error())
        font = bind(gdi,"CreateFontW",ptr,num,num,num,num,num,uint,uint,uint,uint,uint,uint,uint,uint,text)
        def make_font(size,weight):
            return font(-px(size),0,0,0,weight,0,0,0,1,0,0,5,0,"Segoe UI")
        normal,heading = make_font(15,400),make_font(20,600)
        def add(kind, label, x, y, width, height, number=0, face=normal):
            style = 0x50000000 | (0x10000 if number else 0)
            child = create(0,kind,label,style,px(x),px(y),px(width),px(height),window,number,instance,None)
            if not child:
                raise c.WinError(c.get_last_error())
            send(child,0x30,face,1)
        version = json.loads((host.ROOT/"build/web/version.json").read_text())
        version_label = f"v{version['version']}  ·  Build {version['build_number']}"
        add("STATIC","Warehouse is running",22,16,248,30,face=heading)
        add("STATIC",version_label,270,20,144,26)
        add("STATIC",url,22,53,385,23)
        add("STATIC","Keep this window open or minimized while working.",22,80,396,30)
        add("BUTTON","Open Warehouse",22,123,210,37,101)
        add("BUTTON","Stop and exit",245,123,160,37,102)
        show(window,1)
        post(window,OPEN,0,0)
        get = bind(ui,"GetMessageW",num,c.POINTER(w.MSG),ptr,uint,uint)
        translate = bind(ui,"TranslateMessage",num,c.POINTER(w.MSG))
        dispatch = bind(ui,"DispatchMessageW",result,c.POINTER(w.MSG))
        msg = w.MSG()
        while get(c.byref(msg),None,0,0)>0:
            translate(c.byref(msg))
            dispatch(c.byref(msg))
    finally:
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    try:
        desktop(Path(sys.argv[1]))
    except Exception as error:
        c.windll.user32.MessageBoxW(None, "Could not start the local warehouse server.\n"+str(error), TITLE, 0x10)
