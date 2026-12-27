FROM python:3.12-alpine@sha256:3ed2b2d6f92e4b4fce1ae0ea0e6759f05799626387ec288962e947565ab7d3dc AS base
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1

FROM base AS builder
WORKDIR /build
COPY requirements-runtime.lock .
RUN python -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r requirements-runtime.lock

FROM base AS runtime
WORKDIR /app
RUN addgroup -g 10001 -S reports && adduser -u 10001 -S -D -H -G reports reports && apk upgrade --no-cache
COPY --from=builder /opt/venv /opt/venv
COPY --chown=10001:10001 app ./app
ENV PATH="/opt/venv/bin:$PATH"
USER 10001:10001
EXPOSE 8080
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8080", "--workers", "1", "--timeout-graceful-shutdown", "20"]
