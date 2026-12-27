# Tipos e exce??es

Repository.get aceita UUID e retorna Report | None. O router converte aus?ncia em HTTP 404. Pydantic rejeita dados inv?lidos com 422.

## Pr?tica

Anote uma fun??o que recebe uma lista de Report e conte os tipos. Acrescente um teste para entrada inv?lida.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
