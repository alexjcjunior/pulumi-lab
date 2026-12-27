import json
import logging
import os
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Annotated
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.models import Report, ReportInput
from app.repository import Repository

logger = logging.getLogger("reports")
logger.setLevel(logging.INFO)
if not logger.handlers:
    logger.addHandler(logging.StreamHandler())
logger.propagate = False


def body_limit() -> int:
    value = int(os.getenv("REPORTS_MAX_BODY_BYTES", "65536"))
    if not 1 <= value <= 1048576:
        raise ValueError("REPORTS_MAX_BODY_BYTES must be between 1 and 1048576")
    return value


class RequestGuard:
    def __init__(self, app: ASGIApp, max_body: int) -> None:
        self.app = app
        self.max_body = max_body

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return
        request_id = str(uuid4())
        scope.setdefault("state", {})["request_id"] = request_id
        messages: list[Message] = []
        total = 0
        while True:
            message = await receive()
            if message["type"] == "http.disconnect":
                return
            if message["type"] != "http.request":
                continue
            total += len(message.get("body", b""))
            if total > self.max_body:
                response = JSONResponse(
                    {"error": "request_too_large", "request_id": request_id},
                    status_code=413,
                    headers={"X-Request-ID": request_id},
                )
                await response(scope, receive, send)
                return
            messages.append(message)
            if not message.get("more_body", False):
                break

        async def replay() -> Message:
            if messages:
                return messages.pop(0)
            return await receive()

        async def send_response(message: Message) -> None:
            if message["type"] == "http.response.start":
                message.setdefault("headers", []).append(
                    (b"x-request-id", request_id.encode("ascii"))
                )
                logger.info(
                    json.dumps(
                        {
                            "request_id": request_id,
                            "method": scope["method"],
                            "status": message["status"],
                        }
                    )
                )
            await send(message)

        await self.app(scope, replay, send_response)


def repository(request: Request) -> Repository:
    return request.app.state.repository


@asynccontextmanager
async def lifespan(application: FastAPI) -> AsyncIterator[None]:
    application.state.repository = Repository()
    application.state.ready = True
    try:
        yield
    finally:
        application.state.ready = False


def create_app() -> FastAPI:
    application = FastAPI(title="Reports API", lifespan=lifespan)
    application.add_middleware(RequestGuard, max_body=body_limit())
    router = APIRouter()

    @application.exception_handler(RequestValidationError)
    async def validation_error(request: Request, exc: RequestValidationError) -> JSONResponse:
        return JSONResponse(
            {"error": "invalid_request", "request_id": request.state.request_id}, status_code=422
        )

    @application.exception_handler(Exception)
    async def internal_error(request: Request, exc: Exception) -> JSONResponse:
        logger.error(
            json.dumps({"event": "internal_error", "request_id": request.state.request_id})
        )
        return JSONResponse(
            {"error": "internal_error", "request_id": request.state.request_id}, status_code=500
        )

    @router.get("/health/live")
    def live() -> dict[str, str]:
        return {"status": "alive"}

    @router.get("/health/ready")
    def ready(request: Request) -> JSONResponse:
        state = bool(getattr(request.app.state, "ready", False))
        return JSONResponse(
            {"status": "ready" if state else "not_ready"}, status_code=200 if state else 503
        )

    @router.post("/api/v1/reports", response_model=Report, status_code=201)
    def create_report(
        data: ReportInput, repo: Annotated[Repository, Depends(repository)]
    ) -> Report:
        return repo.create(data)

    @router.get("/api/v1/reports", response_model=list[Report])
    def list_reports(repo: Annotated[Repository, Depends(repository)]) -> list[Report]:
        return repo.list()

    @router.get("/api/v1/reports/{report_id}", response_model=Report)
    def get_report(
        report_id: UUID, request: Request, repo: Annotated[Repository, Depends(repository)]
    ) -> Report | JSONResponse:
        item = repo.get(report_id)
        if item is None:
            return JSONResponse(
                {"error": "report_not_found", "request_id": request.state.request_id},
                status_code=404,
            )
        return item

    application.include_router(router)
    return application


app = create_app()
