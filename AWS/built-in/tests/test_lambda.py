"""Unit tests for the pure parts of the spoke Lambdas (no AWS, no MDSS).
Run: python3 -m unittest tests/test_lambda.py   (boto3 must be importable)"""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "spoke", "lambda"))
import forwarder  # noqa: E402
import registrar  # noqa: E402


class ForwarderRecords(unittest.TestCase):
    def test_eventbridge_object_created_becomes_s3_record(self):
        event = {"source": "aws.s3", "region": "eu-central-1", "time": "2026-11-04T10:00:00Z",
                 "detail": {"bucket": {"name": "bucket-a"}, "reason": "PutObject",
                            "object": {"key": "in/a b+c.txt", "size": 12, "etag": "e", "sequencer": "s"}}}
        [(bucket, rec)] = list(forwarder.records(event))
        self.assertEqual(bucket, "bucket-a")
        self.assertEqual(rec["s3"]["object"]["key"], "in/a b+c.txt")   # EventBridge keys are not URL-encoded
        self.assertEqual(rec["eventName"], "ObjectCreated:PutObject")
        self.assertEqual(rec["s3"]["bucket"]["arn"], "arn:aws:s3:::bucket-a")
        self.assertIsNone(json.loads(json.dumps(rec))["s3"]["object"]["versionId"])

    def test_classic_notification_is_unquoted(self):
        event = {"Records": [{"s3": {"bucket": {"name": "bucket-a"}, "object": {"key": "in/a+b%2Bc.txt"}}}]}
        [(bucket, rec)] = list(forwarder.records(event))
        self.assertEqual(rec["s3"]["object"]["key"], "in/a b+c.txt")

    def test_other_sources_ignored(self):
        self.assertEqual(list(forwarder.records({"source": "aws.ec2", "detail": {}})), [])

    def test_cache_refresh_on_force(self):
        forwarder.CACHE.update({"map": {"bucket-a": "cid"}, "map_at": forwarder.time.time()})
        self.assertEqual(forwarder.storage_map()["bucket-a"], "cid")   # fresh cache, no SSM call


class RegistrarHelpers(unittest.TestCase):
    def test_find_key_is_case_insensitive_and_nested(self):
        body = {"Result": 0, "Storage": {"StorageClientId": "abc", "Id": "s1"}}
        self.assertEqual(registrar.find_key(body, "storageClientId"), "abc")
        self.assertEqual(registrar.find_key(body, "storageId", "id"), "s1")
        self.assertIsNone(registrar.find_key(body, "missing"))

    def test_find_items_returns_first_list_of_dicts_with_id(self):
        body = {"groups": [{"id": "g1", "name": "Default"}, {"id": "g2"}], "count": 2}
        self.assertEqual(registrar.item_id(registrar.find_items(body)[0]), "g1")
        self.assertEqual(registrar.find_items({"count": 0}), [])

    def test_storage_name_is_sanitised_and_bounded(self):
        self.assertEqual(registrar.storage_name("aws-", "my_bucket/x"), "aws-my_bucket-x")
        self.assertEqual(len(registrar.storage_name("aws-", "b" * 100)), 60)

    def test_long_names_do_not_collide(self):
        a = registrar.storage_name("aws-", "x" * 70 + "a")
        b = registrar.storage_name("aws-", "x" * 70 + "b")
        self.assertNotEqual(a, b)
        self.assertEqual(a, registrar.storage_name("aws-", "x" * 70 + "a"))   # deterministic

    def test_account_name_changes_with_role(self):
        p = {"StorageNamePrefix": "aws-", "AwsAccountId": "123456789012", "SpokeRoleArn": "arn:aws:iam::123456789012:role/r1"}
        q = {**p, "SpokeRoleArn": "arn:aws:iam::123456789012:role/r2"}
        self.assertNotEqual(registrar.account_name(p, "eu-central-1"), registrar.account_name(q, "eu-central-1"))

    def test_registry_size_guard_fails_before_changes(self):
        registrar.registry_estimate(["b" * 40] * 10)
        with self.assertRaises(RuntimeError):
            registrar.registry_estimate(["b" * 60] * 80)

    def test_credentials_use_role_not_keys(self):
        creds = json.loads(registrar.credentials_json("arn:aws:iam::1:role/spoke", "eu-central-1"))
        self.assertTrue(creds["useIamRole"])
        self.assertEqual(creds["assumeRoleArn"], "arn:aws:iam::1:role/spoke")
        self.assertEqual(creds["accessKeyId"], "")
        self.assertEqual(creds["regionEndpoint"], "eu-central-1")

    def test_multipart_form_body(self):
        m = registrar.Mdss("https://h", "k")
        captured = {}
        m._call = lambda method, path, body=None, content_type=None: captured.update(
            method=method, path=path, body=body.decode(), ct=content_type) or (200, {})
        m.post_form("/api/storage", {"Name": "n", "GroupId": "g"})
        self.assertIn('name="Name"\r\n\r\nn\r\n', captured["body"])
        self.assertTrue(captured["ct"].startswith("multipart/form-data; boundary=----mdss"))

    def test_delete_storage_stops_running_scans_first(self):
        m = registrar.Mdss("https://h", "k")
        calls = []
        def fake(method, path, body=None, content_type=None):
            calls.append((method, path))
            if method == "DELETE" and len([c for c in calls if c[0] == "DELETE"]) == 1:
                return 409, {"runningScans": [{"scanId": "scan-1"}]}
            return 200, {}
        m._call = fake
        registrar.time.sleep = lambda s: None
        self.assertEqual(registrar.delete_storage(m, "sid"), 200)
        self.assertIn(("POST", "/api/scan/stop/scan-1"), calls)
        self.assertEqual([c for c in calls if c[0] == "DELETE"], [("DELETE", "/api/storage/sid")] * 2)


if __name__ == "__main__":
    unittest.main()
