import argparse
import gzip
import http.server
import os
import shutil
import ssl
import tempfile
from functools import partial
from pathlib import Path

SERVER_DIR = Path(__file__).resolve().parent
ROOT = SERVER_DIR.parent / "builds" / "web"
CERT = SERVER_DIR / "certs" / "cert.pem"
KEY = SERVER_DIR / "certs" / "key.pem"


def compress_wasm(source):
    target = source.with_suffix(".wasm.gz")
    with source.open("rb") as original:
        stat = os.fstat(original.fileno())
        with tempfile.NamedTemporaryFile(dir=source.parent, delete=False) as temp:
            temp_path = Path(temp.name)
            try:
                with gzip.GzipFile(filename="", mode="wb", fileobj=temp, mtime=0) as compressed:
                    shutil.copyfileobj(original, compressed)
                temp.close()
                # Tie the sidecar to this export and publish only when complete.
                os.utime(temp_path, ns=(stat.st_atime_ns, stat.st_mtime_ns))
                temp_path.replace(target)
            finally:
                temp_path.unlink(missing_ok=True)
    return target


def accepts_gzip(headers):
    weights = {}
    for header in headers.get_all("Accept-Encoding", []):
        for entry in header.split(","):
            encoding, *params = entry.lower().split(";")
            weight = 1.0
            for param in params:
                name, _, value = param.partition("=")
                if name.strip() == "q":
                    try:
                        weight = float(value)
                    except ValueError:
                        weight = 0.0
            weights[encoding.strip()] = weight
    return 0.0 < weights.get("gzip", weights.get("*", 0.0)) <= 1.0


class Handler(http.server.SimpleHTTPRequestHandler):
    _wasm_request = False
    _gzip_path = None

    def send_head(self):
        path = Path(super().translate_path(self.path))
        self._wasm_request = path.suffix == ".wasm"
        self._gzip_path = None
        if self._wasm_request and accepts_gzip(self.headers):
            sidecar = path.with_suffix(".wasm.gz")
            try:
                if (sidecar.is_file() and path.is_file()
                        and sidecar.stat().st_mtime_ns == path.stat().st_mtime_ns):
                    self._gzip_path = str(sidecar)
            except OSError:
                pass  # Missing sidecar or a build in progress: serve the original.
        return super().send_head()

    def translate_path(self, path):
        return self._gzip_path or super().translate_path(path)

    def guess_type(self, path):
        return "application/wasm" if path == self._gzip_path else super().guess_type(path)

    def send_response(self, code, message=None):
        super().send_response(code, message)
        if code == 200 and self._gzip_path is not None:
            self.send_header("Content-Encoding", "gzip")

    # Revalidate on every load so a rebuilt .pck is never served stale.
    def end_headers(self):
        if self._wasm_request:
            self.send_header("Vary", "Accept-Encoding")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--compress-wasm", action="store_true",
                        help="precompress the exported WASM and exit")
    if parser.parse_args().compress_wasm:
        path = compress_wasm(ROOT / "index.wasm")
        print(f"Wrote {path} ({path.stat().st_size:,} bytes)")
        return

    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(CERT, KEY)
    with http.server.ThreadingHTTPServer(
        ("0.0.0.0", 8443), partial(Handler, directory=ROOT)
    ) as server:
        server.socket = ctx.wrap_socket(server.socket, server_side=True)
        print("Serving Majesty on https://0.0.0.0:8443", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
