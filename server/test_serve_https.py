import gzip
import http.client
import http.server
import os
import tempfile
import threading
import unittest
from functools import partial
from pathlib import Path

from server.serve_https import Handler, compress_wasm


class WasmDeliveryTest(unittest.TestCase):
    def test_negotiation_and_stale_sidecar(self):
        with tempfile.TemporaryDirectory() as root:
            wasm = Path(root) / "index.wasm"
            original = b"\0asm" * 128
            wasm.write_bytes(original)
            handler = partial(Handler, directory=root)
            with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
                thread = threading.Thread(target=server.serve_forever)
                thread.start()
                try:
                    status, headers, body = self.request(server, "GET", "gzip")
                    self.assertEqual((status, body), (200, original))
                    self.assertNotIn("content-encoding", headers)

                    sidecar = compress_wasm(wasm)
                    status, headers, body = self.request(server, "GET", "br, gzip")
                    self.assertEqual(status, 200)
                    self.assertEqual(headers["content-type"], "application/wasm")
                    self.assertEqual(headers["content-encoding"], "gzip")
                    self.assertEqual(headers["vary"], "Accept-Encoding")
                    self.assertEqual(int(headers["content-length"]), len(body))
                    self.assertEqual(gzip.decompress(body), original)

                    status, headers, body = self.request(server, "HEAD", "gzip")
                    self.assertEqual((status, body), (200, b""))
                    self.assertEqual(headers["content-encoding"], "gzip")
                    self.assertEqual(int(headers["content-length"]), sidecar.stat().st_size)
                    status, headers, body = self.request(
                        server, "GET", "gzip", {"If-Modified-Since": headers["last-modified"]}
                    )
                    self.assertEqual((status, body), (304, b""))
                    self.assertEqual(headers["vary"], "Accept-Encoding")

                    status, headers, body = self.request(server, "GET", "*, gzip;q=0")
                    self.assertEqual((status, body), (200, original))
                    self.assertNotIn("content-encoding", headers)
                    self.assertEqual(headers["vary"], "Accept-Encoding")

                    rebuilt = original + b"new build"
                    wasm.write_bytes(rebuilt)
                    newer = sidecar.stat().st_mtime_ns + 1_000_000_000
                    os.utime(wasm, ns=(newer, newer))
                    status, headers, body = self.request(server, "GET", "gzip")
                    self.assertEqual((status, body), (200, rebuilt))
                    self.assertNotIn("content-encoding", headers)
                finally:
                    server.shutdown()
                    thread.join()

    @staticmethod
    def request(server, method, encoding, extra_headers=None):
        connection = http.client.HTTPConnection(*server.server_address, timeout=5)
        try:
            headers = {"Accept-Encoding": encoding, **(extra_headers or {})}
            connection.request(method, "/index.wasm?test=1", headers=headers)
            response = connection.getresponse()
            return response.status, {k.lower(): v for k, v in response.getheaders()}, response.read()
        finally:
            connection.close()
