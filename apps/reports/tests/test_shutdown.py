import os
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


def test_sigterm_waits_for_request_and_lifespan(tmp_path: Path):
    marker = tmp_path / "started"
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    env = os.environ | {"REPORTS_STARTED_FILE": str(marker)}
    log = tmp_path / "uvicorn.log"
    with log.open("w+") as output:
        process = subprocess.Popen(
            [
                sys.executable,
                "-m",
                "uvicorn",
                "tests.shutdown_fixture:app",
                "--host",
                "127.0.0.1",
                "--port",
                str(port),
            ],
            env=env,
            stdout=output,
            stderr=subprocess.STDOUT,
        )
        try:
            base = f"http://127.0.0.1:{port}"
            for _ in range(100):
                try:
                    with urllib.request.urlopen(base + "/health/ready", timeout=1) as response:
                        assert response.status == 200
                    break
                except (urllib.error.URLError, TimeoutError):
                    if process.poll() is not None:
                        raise AssertionError("server exited before readiness")
                    time.sleep(0.05)
            else:
                raise AssertionError("server did not become ready")

            def request():
                with urllib.request.urlopen(base + "/test/in-flight", timeout=10) as response:
                    return response.status, response.read()

            with ThreadPoolExecutor(max_workers=1) as pool:
                future = pool.submit(request)
                for _ in range(100):
                    if marker.exists():
                        break
                    time.sleep(0.02)
                assert marker.exists()
                process.send_signal(signal.SIGTERM)
                status, body = future.result(timeout=10)
                assert status == 200 and b"finished" in body
            code = process.wait(timeout=15)
            output.flush()
            content = log.read_text()
            assert "Application startup complete" in content
            assert "Application shutdown complete" in content
            assert "Finished server process" in content
            assert code in (0, -signal.SIGTERM)
            with socket.socket() as sock:
                sock.settimeout(1)
                assert sock.connect_ex(("127.0.0.1", port)) != 0
            print(f"uvicorn returncode={code}; in-flight HTTP={status}; port released")
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=15)
