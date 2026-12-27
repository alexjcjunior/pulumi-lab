# Objetos e encapsulamento

Repository re?ne dados e opera??es. O atributo _items sinaliza implementa??o interna, enquanto create, list e get s?o a interface p?blica.

## Pr?tica

Crie duas inst?ncias e compare suas listas. Explique por que o lock pertence a cada inst?ncia.

Execute `cd apps/reports && .venv/bin/pytest -v`. A API local usa `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`. Consulte `curl http://127.0.0.1:8080/health/ready`.

## Entrevista

Como esse conceito ajuda a diagnosticar falhas de disponibilidade ou concorr?ncia? Consulte [respostas comentadas](respostas.md).
