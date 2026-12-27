# Pytest e cobertura

TestClient executa lifespan para isolar dados. Os testes ASGI verificam corpos fragmentados. Um subprocesso valida SIGTERM e requisi??o em andamento.

## Pr?tica

Rode pytest --cov=app. Identifique linhas n?o cobertas e proponha um cen?rio observ?vel para uma delas.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
