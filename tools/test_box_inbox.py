import base64
import http.client
import json
import threading
import warehouse_server as server
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import box_inbox as inbox


class BoxInboxTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name)/"storage.db"
        key = patch.object(inbox,"KEY","local-test")
        key.start()
        self.addCleanup(key.stop)
        admins = patch.dict(inbox.os.environ, {"WAREHOUSE_ADMIN_IDS":"1,3","MOONSHOT_API_KEY":""})
        admins.start()
        self.addCleanup(admins.stop)
        self.data = {"action":"submit", "photos":[base64.b64encode(b"\xff\xd8\xffmock").decode()],
            "nonce":"1"*32, "branch":"A", "fields":{"lot":"003", "price":"99"}, "worker":"Spoofed"}

    def request(self, user="1", branch="A", item=None, payload=None):
        return inbox.handle(self.path, {"id":user,"name":"Worker "+user}, user, {branch},
            "GET" if payload is None else "POST", {} if item is None else {"id":[str(item)]},payload)

    def test_scope_and_review(self):
        job=self.request("2",payload=self.data)
        self.assertEqual(job,self.request("2",payload=self.data))
        self.assertFalse(self.request("2")["admin"])
        self.assertEqual(self.request(branch="B")["requests"],[])
        item=job["id"]
        with self.assertRaises(PermissionError):
            self.request("2",item=item)
        with self.assertRaises(PermissionError):
            self.request(branch="B",item=item)
        with self.assertRaises(PermissionError):
            self.request("2",branch="B",payload=self.data)
        self.assertEqual(len(self.request()["requests"]),1)
        self.assertNotIn("photos",self.request()["requests"][0])
        with patch.object(inbox,"recognize",return_value={"name":"Resin","lot":"428"}) as mock:
            self.assertTrue(inbox.process_next(self.path))
            self.assertFalse(inbox.process_next(self.path))
            mock.assert_called_once_with(self.data["photos"],"local-test")
        detail=self.request(item=item)
        self.assertEqual(detail["fields"],{"name":"Resin","lot":"003"})
        self.assertEqual(detail["worker"],"Worker 2")
        self.assertEqual(detail["state"],"ready")
        self.request(item=item,payload={"action":"claim"})
        with self.assertRaises(inbox.Conflict):
            self.request("3",item=item,payload={"action":"claim"})
        with self.assertRaises(inbox.Conflict):
            self.request("3",item=item,payload={"action":"complete"})
        self.request(item=item,payload={"action":"complete"})
        self.assertEqual(self.request()["requests"],[])

    def test_selected_branch_for_multi_branch_admin(self):
        a = self.request("2",payload=self.data)["id"]
        b = self.request("2",branch="B",payload={**self.data,"branch":"B"})["id"]
        def read(query):
            return inbox.handle(self.path, {"id":"1"}, "1", {"A","B"}, "GET", query, None)
        rows = read({"branch_id":["B"]})["requests"]
        self.assertEqual([row["id"] for row in rows], [b])
        for query in ({"branch_id":["A","B"]}, {"branch_id":["C"]}, {"branch_id":["B"],"id":[str(a)]}):
            with self.assertRaises(PermissionError):
                read(query)

    def test_no_key_and_retry(self):
        inbox.KEY=""
        job=self.request("2",payload=self.data)
        self.assertEqual(job["state"],"manual")
        item=job["id"]
        self.assertEqual(self.request(item=item)["photos"],self.data["photos"])
        with self.assertRaises(PermissionError):
            self.request("2",payload={"action":"configure","key":"local-test"})
        self.request(payload={"action":"configure","key":"local-test"})
        self.request(item=item,payload={"action":"retry"})
        with patch.object(inbox,"recognize",side_effect=TimeoutError()):
            self.assertTrue(inbox.process_next(self.path))
        self.assertEqual(self.request(item=item)["state"],"manual")
        self.request(item=item,payload={"action":"dismiss"})
        self.assertEqual(self.request()["requests"],[])

    def test_http_inbox_auth_and_automatic_prefill(self):
        def upstream(route, auth):
            if route == "/admin-user/info":
                profile = {"id": 1 if auth=="Bearer admin" else 2, "name":"Staff"}
                return 200, json.dumps({"data":profile}).encode()
            self.assertEqual(route,"/branch/ref")
            return 200, b'{"data":[{"id":"A"}]}'

        with patch.object(server,"DB",self.path), patch.object(server,"upstream",side_effect=upstream):
            host = server.ThreadingHTTPServer(("127.0.0.1",0),server.Warehouse)
            thread = threading.Thread(target=host.serve_forever,daemon=True)
            thread.start()
            def call(auth=None,payload=None,query="",origin=None):
                connection = http.client.HTTPConnection("127.0.0.1",host.server_port,timeout=5)
                try:
                    headers={"Content-Type":"application/json"}
                    if auth:
                        headers["Authorization"]="Bearer "+auth
                    if origin:
                        headers["Origin"]=origin
                    connection.request("POST" if payload else "GET","/warehouse-api/box-requests"+query,
                                       json.dumps(payload) if payload else None,headers)
                    response = connection.getresponse()
                    return response.status,response.read()
                finally:
                    connection.close()
            try:
                self.assertEqual(call()[0],403)
                self.assertEqual(call("admin",origin="https://other.invalid")[0],403)
                code, raw = call("counter",self.data)
                self.assertEqual(code,200)
                self.assertEqual(json.loads(raw)["data"]["state"],"pending")
                self.assertEqual(call("counter",query="?id=1")[0],403)
                with patch.object(inbox.urllib.request,"build_opener") as opener:
                    mock = opener.return_value.open.return_value.__enter__.return_value
                    answer = {"name":"Dental Flow","barcode":"0039","lot":"777","price":"99"}
                    mock.read.return_value=json.dumps({"choices":[{"message":{"content":json.dumps(answer)}}]}).encode()
                    self.assertTrue(inbox.process_next(self.path))
                    request = opener.return_value.open.call_args.args[0]
                    self.assertEqual(request.get_header("Authorization"),"Bearer local-test")
                    self.assertNotIn(b"Staff",request.data)
                status,raw=call("admin")
                self.assertEqual(status,200)
                item=json.loads(raw)["data"]["requests"][0]
                self.assertEqual(item["state"],"ready")
                self.assertEqual(item["fields"],{"name":"Dental Flow","barcode":"0039","lot":"003"})
                self.assertNotIn("photos",item)
                self.assertEqual(json.loads(call("admin",query="?id=1")[1])["data"]["photos"],self.data["photos"])
            finally:
                host.shutdown()
                host.server_close()
                thread.join()

    def test_invalid_pictures(self):
        for photos in [[],["bad"],["aGVsbG8="],self.data["photos"]*5]:
            with self.assertRaises(ValueError):
                self.request("2",payload=dict(self.data,photos=photos))
        self.assertEqual(self.request()["requests"],[])


if __name__ == "__main__":
    unittest.main()
