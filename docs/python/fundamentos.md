# Vari?veis e estruturas

Em app/repository.py, self._items associa UUID a Report. list(self._items.values()) produz uma nova lista sob o lock.

## Pr?tica

Inspecione a lista vazia e depois crie um relat?rio. Escreva uma fun??o que conte resultados por tipo.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
