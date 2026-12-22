"""Win32 app window with an embedded WebView2 and a private user profile."""
import ctypes as c
from ctypes import wintypes as w
from contextlib import closing
import os
import json
from pathlib import Path
import socket
import sys
import threading
from uuid import UUID

import box_inbox
import warehouse_server as host

TITLE = "Oyudent Warehouse"
CLASS = "OyudentWarehouseDesktop"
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


# The interface layout is fixed by Microsoft's WebView2.h (base interfaces
# only). build.py checks these slots and handler IIDs against the pinned SDK.
SLOTS = {
    "ICoreWebView2Environment": {"CreateCoreWebView2Controller": 3},
    "ICoreWebView2Controller": {
        "put_IsVisible": 4, "put_Bounds": 6, "MoveFocus": 12,
        "NotifyParentWindowPositionChanged": 23, "Close": 24, "get_CoreWebView2": 25,
    },
    "ICoreWebView2": {"Navigate": 5},
}
HANDLERS = {
    "ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler": "4e8a3389-c9d8-4bd2-b6b5-124fee6cc14d",
    "ICoreWebView2CreateCoreWebView2ControllerCompletedHandler": "6c4819f3-c9b7-4260-8127-c9f5bde7f68c",
}
PTR = c.c_void_p
HRESULT = c.c_int32


def check(hr, stage):
    if hr < 0:
        raise OSError(f"{stage} (0x{hr & 0xffffffff:08x}). "
                      "Check that Microsoft Edge WebView2 Runtime (x64) is installed.")


def method(obj, slot, result, *types):
    address = c.cast(obj, c.POINTER(c.POINTER(PTR)))[0][slot]
    return c.WINFUNCTYPE(result, PTR, *types)(address)


def invoke(obj, interface, name, types=(), *args):
    fn = method(obj, SLOTS[interface][name], HRESULT, *types)
    check(fn(obj, *args), name)


class Completion:
    """A COM completion handler kept alive by the UI thread's message loop."""
    def __init__(self, iid, done, failed):
        ids = {UUID(iid).bytes_le, UUID("00000000-0000-0000-c000-000000000046").bytes_le}
        self.refs = 1

        @c.WINFUNCTYPE(c.c_uint32, PTR)
        def add_ref(this):
            self.refs += 1
            return self.refs

        @c.WINFUNCTYPE(c.c_uint32, PTR)
        def release(this):
            self.refs -= 1
            return self.refs

        @c.WINFUNCTYPE(HRESULT, PTR, PTR, c.POINTER(PTR))
        def query(this, riid, output):
            output[0] = None
            if c.string_at(riid, 16) not in ids:
                return -2147467262  # E_NOINTERFACE
            output[0] = this
            self.refs += 1
            return 0

        @c.WINFUNCTYPE(HRESULT, PTR, HRESULT, PTR)
        def complete(this, status, obj):
            try:
                check(status, "WebView2 startup")
                if not obj:
                    raise OSError("WebView2 returned no interface.")
                done(obj)
            except Exception as exc:
                failed(exc)
            return 0

        self.callbacks = (query, add_ref, release, complete)
        self.vtable = (PTR * 4)(*(c.cast(f, PTR) for f in self.callbacks))
        self.address = c.pointer(c.cast(self.vtable, PTR))


def desktop(home):
    ui = c.WinDLL("user32", use_last_error=True)
    ole = c.WinDLL("ole32")
    kernel = c.WinDLL("kernel32", use_last_error=True)
    text, num, uint = w.LPCWSTR, c.c_int, w.UINT
    result = c.c_ssize_t
    callback = c.WINFUNCTYPE(result, PTR, uint, w.WPARAM, w.LPARAM)

    def bind(lib, name, ret, *args):
        fn = getattr(lib, name)
        fn.restype, fn.argtypes = ret, list(args)
        return fn

    find = bind(ui, "FindWindowW", PTR, text, text)
    post = bind(ui, "PostMessageW", num, PTR, uint, w.WPARAM, w.LPARAM)
    existing = find(CLASS, None)
    if existing:
        post(existing, OPEN, 0, 0)
        return

    # A stable loopback origin preserves the user's count drafts across upgrades.
    port = int(os.environ.get("WAREHOUSE_PORT", "8781"))
    server = serve(home, port)
    url = f"http://127.0.0.1:{server.server_port}/"
    controller = None
    core = PTR()
    initialized = False
    stopping = False
    error = None
    try:
        check(bind(ole, "CoInitializeEx", HRESULT, PTR, uint)(None, 2), "COM startup")
        initialized = True
        bind(ui, "SetProcessDPIAware", num)()
        instance = bind(kernel, "GetModuleHandleW", PTR, text)(None)
        default = bind(ui, "DefWindowProcW", result, PTR, uint, w.WPARAM, w.LPARAM)
        show = bind(ui, "ShowWindow", num, PTR, num)
        foreground = bind(ui, "SetForegroundWindow", num, PTR)
        destroy = bind(ui, "DestroyWindow", num, PTR)
        quit_loop = bind(ui, "PostQuitMessage", None, num)
        message = bind(ui, "MessageBoxW", num, PTR, text, text, uint)
        create = bind(ui, "CreateWindowExW", PTR, uint, text, text, uint,
                      num, num, num, num, PTR, PTR, PTR, PTR)
        get_size = bind(ui, "GetSystemMetrics", num, num)
        bounds = bind(ui, "GetClientRect", num, PTR, c.POINTER(w.RECT))
        dpi = bind(ui, "GetDpiForSystem", uint)()

        class WindowClass(c.Structure):
            _fields_ = [("style", uint), ("proc", callback), ("classExtra", num),
                        ("windowExtra", num), ("instance", PTR), ("icon", PTR),
                        ("cursor", PTR), ("background", PTR), ("menu", text), ("name", text)]

        def control(name, types=(), *args):
            invoke(controller, "ICoreWebView2Controller", name, types, *args)

        def fit(hwnd):
            rect = w.RECT()
            if bounds(hwnd, c.byref(rect)) and rect.right > 0 and rect.bottom > 0:
                control("put_Bounds", (w.RECT,), rect)

        def failed(exc):
            nonlocal error
            error = str(exc)
            post(window, 0x10, 0, 0)

        @callback
        def events(hwnd, event, wp, lp):
            nonlocal stopping
            if event == OPEN:
                if ui.IsIconic(PTR(hwnd)):
                    show(hwnd, 9)
                foreground(hwnd)
                return 0
            if event == 0x10:  # WM_CLOSE
                if not stopping and (error or message(hwnd, "Close Warehouse? Save your work first.",
                                                       TITLE, 0x124) == 6):
                    stopping = True
                    destroy(hwnd)
                return 0
            if event == 2:  # WM_DESTROY
                stopping = True
                quit_loop(0)
                return 0
            if controller and not stopping:
                try:
                    if event == 5:  # WM_SIZE
                        control("put_IsVisible", (num,), int(wp != 1))
                        if wp != 1:
                            fit(hwnd)
                        return 0
                    if event == 3:
                        control("NotifyParentWindowPositionChanged")
                    if event == 7:
                        control("MoveFocus", (num,), 0)
                except OSError as exc:
                    failed(exc)
            return default(hwnd, event, wp, lp)

        cursor = bind(ui, "LoadCursorW", PTR, PTR, PTR)(None, 32512)
        load = bind(ui, "LoadImageW", PTR, PTR, text, uint, num, num, uint)
        icon = load(None, str(Path(__file__).with_name("warehouse.ico")), 1, 0, 0, 0x50)
        wc = WindowClass(0, events, 0, 0, instance, icon, cursor, 6, None, CLASS)
        if not bind(ui, "RegisterClassW", w.ATOM, c.POINTER(WindowClass))(c.byref(wc)):
            raise c.WinError(c.get_last_error())
        width = min(round(1360*dpi/96), get_size(0)*9//10)
        height = min(round(880*dpi/96), get_size(1)*9//10)
        version = json.loads((host.ROOT/"build/web/version.json").read_text())
        title = f"{TITLE}  ·  v{version['version']}  ·  Build {version['build_number']}"
        window = create(0, CLASS, title, 0x02CF0000, (get_size(0)-width)//2,
                        (get_size(1)-height)//2, width, height, None, None, instance, None)
        if not window:
            raise c.WinError(c.get_last_error())

        def on_controller(obj):
            nonlocal controller
            if stopping:
                return
            method(obj, 1, c.c_uint32)(obj)  # Retain beyond Invoke.
            controller = obj
            control("get_CoreWebView2", (c.POINTER(PTR),), c.byref(core))
            fit(window)
            control("put_IsVisible", (num,), 1)
            invoke(core, "ICoreWebView2", "Navigate", (text,), url)

        ready = Completion(HANDLERS["ICoreWebView2CreateCoreWebView2ControllerCompletedHandler"],
                           on_controller, failed)

        def on_environment(env):
            if not stopping:
                invoke(env, "ICoreWebView2Environment", "CreateCoreWebView2Controller",
                       (PTR, PTR), window, ready.address)

        factory = Completion(HANDLERS["ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler"],
                             on_environment, failed)
        loader = c.WinDLL(str(Path(__file__).with_name("WebView2Loader.dll")))
        start = bind(loader, "CreateCoreWebView2EnvironmentWithOptions", HRESULT, text, text, PTR, PTR)
        check(start(None, str(home/"WebView2"), None, factory.address), "WebView2 runtime")
        show(window, 1)
        get = bind(ui, "GetMessageW", num, c.POINTER(w.MSG), PTR, uint, uint)
        translate = bind(ui, "TranslateMessage", num, c.POINTER(w.MSG))
        dispatch = bind(ui, "DispatchMessageW", result, c.POINTER(w.MSG))
        msg = w.MSG()
        while get(c.byref(msg), None, 0, 0) > 0:
            translate(c.byref(msg))
            dispatch(c.byref(msg))
        if error:
            raise OSError(error)
    finally:
        stopping = True
        if controller:
            if core:
                method(core, 2, c.c_uint32)(core)
            method(controller, SLOTS["ICoreWebView2Controller"]["Close"], HRESULT)(controller)
            method(controller, 2, c.c_uint32)(controller)
        if initialized:
            ole.CoUninitialize()
        host.pc_assistant.workspace.close()
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    try:
        desktop(Path(sys.argv[1]))
    except Exception as error:
        c.windll.user32.MessageBoxW(None, "Could not start Warehouse.\n"+str(error), TITLE, 0x10)
