import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import warehouse_server as server


class CountReports(unittest.TestCase):
    def test_account_and_branch_must_be_verified(self):
        with patch.object(server,"upstream",side_effect=[
            (200,b'{"data":{"id":17}}'),(200,b'{"data":[{"branch_id":"a"}]}')
        ]):
            self.assertEqual(server.account("Bearer test","a"),"17")
        with patch.object(server,"upstream",side_effect=[
            (200,b'{"data":{"id":17}}'),(200,b'{"data":[{"id":"b"}]}')
        ]):
            with self.assertRaises(PermissionError):
                server.account("Bearer test","a")
        with patch.object(server,"upstream",return_value=(401,b'{}')):
            with self.assertRaises(PermissionError):
                server.account("Bearer test","a")
        with self.assertRaises(PermissionError):
            server.account("","a")

    def test_snapshot_storage_and_duplicate_retry(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(server,"DB",Path(folder)/"test.db"):
            rows = [dict(product="Flow",detail="Лот",expected=3,counted=0,at="2026-12-18",key="k")]
            result = server.reports("1","a",rows)
            self.assertEqual(result,server.reports("1","a",rows))
            self.assertEqual(len(server.reports("1","a")),1)
            self.assertEqual(server.reports("1","a",report_id=result["id"]),rows)
            for uid,branch in [("2","a"),("1","b")]:
                self.assertEqual(server.reports(uid,branch),[])
                with self.assertRaises(PermissionError):
                    server.reports(uid,branch,report_id=result["id"])
            for value in [-1, 0.1, None, True, '0']:
                with self.assertRaises(ValueError):
                    server.reports("1","a",[dict(rows[0],counted=value)])

if __name__ == "__main__":
    unittest.main()
