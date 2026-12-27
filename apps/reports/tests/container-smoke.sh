#!/usr/bin/env bash
set -Eeuo pipefail
image="$1"
name="reports-ci-$$"
cleanup() { docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run -d --name "$name" --read-only --cap-drop ALL --security-opt no-new-privileges --cpus 0.5 --memory 256m -p 127.0.0.1::8080 "$image" >/dev/null
test "$(docker inspect --format '{{.Config.Image}}' "$name")" = "$image"
test "$(docker inspect --format '{{.Config.User}}' "$name")" = '10001:10001'
test "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' "$name")" = true
test "$(docker inspect --format '{{json .HostConfig.CapDrop}}' "$name")" = '["ALL"]'
port="$(docker port "$name" 8080/tcp | cut -d: -f2)"
for _ in {1..30}; do
    if curl -fsS "http://127.0.0.1:$port/health/ready" >/dev/null 2>&1; then break; fi
    sleep 1
done
REPORTS_TEST_PORT="$port" python3 - <<'PYTHON'
import json, os, urllib.error, urllib.request
base = "http://127.0.0.1:" + os.environ["REPORTS_TEST_PORT"]
def request(path, data=None):
    req = urllib.request.Request(base + path, data=data, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.status, r.read(), r.headers
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read(), exc.headers
for path in ("/health/live", "/health/ready", "/docs"):
    assert request(path)[0] == 200
status, body, headers = request("/api/v1/reports", b'{"name":"test","type":"csv"}')
assert status == 201 and headers["X-Request-ID"]
ident = json.loads(body)["id"]
assert request("/api/v1/reports")[0] == 200
assert request("/api/v1/reports/" + ident)[0] == 200
assert request("/api/v1/reports/00000000-0000-0000-0000-000000000000")[0] == 404
assert request("/api/v1/reports", b"{")[0] == 422
assert request("/api/v1/reports", b"x" * 65537)[0] == 413
PYTHON
docker exec "$name" sh -c 'test "$(id -u)" = 10001; grep -Eq "^CapEff:[[:space:]]+0+$" /proc/1/status; grep -Eq "^NoNewPrivs:[[:space:]]+1$" /proc/1/status'
docker logs "$name" 2>&1 | grep -q '"request_id"'
docker stop -t 25 "$name" >/dev/null
docker logs "$name" 2>&1 | grep -q 'Application shutdown complete'
test "$(docker inspect --format '{{.State.ExitCode}}' "$name")" = 0
docker rm "$name" >/dev/null
trap - EXIT
