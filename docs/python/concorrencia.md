# Locks e asyncio

As rotas s?ncronas podem rodar em threads. O lock protege o mapa em cada opera??o. RequestGuard usa await para receber eventos ASGI sem bloquear o loop.

## Pr?tica

Explique por que um lock de threading n?o compartilha dados entre processos. Execute o teste de cria??o concorrente.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
