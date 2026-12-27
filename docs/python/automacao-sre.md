# SRE e automa??o

Readiness reflete inicializa??o do reposit?rio. Request ID e status aparecem em logs JSON sem corpo. Timeouts e sinais facilitam diagn?stico e desligamento.

## Pr?tica

Consulte /health/ready e relacione a resposta a uma readiness probe. Explique por que liveness e readiness s?o diferentes.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
