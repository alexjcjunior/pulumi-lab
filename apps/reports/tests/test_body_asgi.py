import asyncio
import json
from collections import deque

import pytest

from app.main import RequestGuard


@pytest.mark.parametrize(
    ("headers", "messages", "expected_status"),
    [
        ([(b"content-length", b"4")], [(b"data", False)], 200),
        ([(b"content-length", b"5")], [(b"abcde", False)], 413),
        ([], [(b"ab", True), (b"cd", False)], 200),
        ([], [(b"ab", True), (b"cde", False)], 413),
    ],
)
def test_body_events(headers, messages, expected_status):
    async def run():
        chunks = deque(
            {"type": "http.request", "body": chunk, "more_body": more} for chunk, more in messages
        )
        sent = []
        consumed = []

        async def downstream(scope, receive, send):
            while True:
                event = await receive()
                consumed.append(event.get("body", b""))
                if not event.get("more_body"):
                    break
            await send({"type": "http.response.start", "status": 200, "headers": []})
            await send({"type": "http.response.body", "body": b"ok"})

        async def receive():
            return chunks.popleft()

        async def send(event):
            sent.append(event)

        scope = {"type": "http", "method": "POST", "headers": headers}
        await RequestGuard(downstream, 4)(scope, receive, send)
        assert sent[0]["status"] == expected_status
        if expected_status == 200:
            assert b"".join(consumed) == b"".join(part for part, _ in messages)
        else:
            assert json.loads(sent[-1]["body"])["error"] == "request_too_large"
        assert dict(sent[0]["headers"])[b"x-request-id"]

    asyncio.run(run())


def test_disconnected_client():
    async def run():
        chunks = deque(
            [
                {"type": "http.request", "body": b"a", "more_body": True},
                {"type": "http.disconnect"},
            ]
        )
        sent = []
        called = False

        async def downstream(scope, receive, send):
            nonlocal called
            called = True

        async def receive():
            return chunks.popleft()

        async def send(event):
            sent.append(event)

        await RequestGuard(downstream, 4)({"type": "http", "method": "POST"}, receive, send)
        assert not called
        assert sent == []

    asyncio.run(run())
