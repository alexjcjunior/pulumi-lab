# Valida??o

ReportInput restringe tamanho e tipo dos campos, rejeita extras e remove espa?os. Report ? imut?vel e registra UUID e datas UTC.

## Pr?tica

Envie name vazio e depois um tipo num?rico. Observe o erro padronizado sem exposi??o dos dados.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
