# Rotas, decorators e depend?ncias

O decorator @router.post registra a fun??o. Depends(repository) recupera o reposit?rio associado ao lifespan da aplica??o. /docs apresenta o OpenAPI.

## Pr?tica

Consulte /docs. Identifique qual resposta HTTP indica uma cria??o e qual indica um UUID inv?lido.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
