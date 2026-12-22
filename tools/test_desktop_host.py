"""Exercise the desktop callback bridge locally without a Windows installation."""
import ctypes as c
import unittest
from unittest.mock import patch
from uuid import UUID

from windows import desktop


class DesktopBridgeTest(unittest.TestCase):
    def test_com_ownership_and_completion(self):
        # On non-Windows hosts use the platform C ABI to exercise vtable
        # marshalling. The Microsoft ABI is checked against the SDK at build.
        with patch.object(c, "WINFUNCTYPE", getattr(c, "WINFUNCTYPE", c.CFUNCTYPE), create=True):
            completed, errors = [], []
            iid = desktop.HANDLERS["ICoreWebView2CreateCoreWebView2ControllerCompletedHandler"]
            handler = desktop.Completion(iid, completed.append, errors.append)
            obj = handler.address
            query = desktop.method(obj, 0, desktop.HRESULT, desktop.PTR, c.POINTER(desktop.PTR))
            ptr = desktop.PTR()
            self.assertEqual(query(obj, UUID(iid).bytes_le, c.byref(ptr)), 0)
            self.assertEqual(ptr.value, c.cast(obj, desktop.PTR).value)
            self.assertEqual(handler.refs, 2)
            self.assertEqual(desktop.method(obj, 2, c.c_uint32)(obj), 1)
            self.assertLess(query(obj, bytes(16), c.byref(ptr)), 0)
            self.assertIsNone(ptr.value)
            invoke = desktop.method(obj, 3, desktop.HRESULT, desktop.HRESULT, desktop.PTR)
            handle = (1 << 36) + 42
            self.assertEqual(invoke(obj, 0, handle), 0)
            self.assertEqual(completed, [handle])
            self.assertEqual(invoke(obj, -2147024894, 0), 0)
            self.assertEqual(len(errors), 1)
            self.assertIn("WebView2 Runtime", str(errors[0]))

    def test_navigation_targets_embedded_control(self):
        seen = []
        convention = getattr(c, "WINFUNCTYPE", c.CFUNCTYPE)
        with patch.object(c, "WINFUNCTYPE", convention, create=True):
            @convention(desktop.HRESULT, desktop.PTR, c.c_wchar_p)
            def navigate(this, url):
                seen.append(url)
                return 0
            vtable = (desktop.PTR * 6)()
            vtable[5] = c.cast(navigate, desktop.PTR)
            view = c.pointer(c.cast(vtable, desktop.PTR))
            address = "http://127.0.0.1:8781/"
            desktop.invoke(view, "ICoreWebView2", "Navigate", (c.c_wchar_p,), address)
            self.assertEqual(seen, [address])


if __name__ == "__main__":
    unittest.main()
