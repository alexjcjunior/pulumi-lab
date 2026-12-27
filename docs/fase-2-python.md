# Fase 2 ? Reports API

A aplica??o FastAPI executa um ?nico worker Uvicorn e usa reposit?rio em
mem?ria. Os registros s?o perdidos no rein?cio e n?o s?o compartilhados
entre processos ou r?plicas. A API n?o possui autentica??o ou autoriza??o.
PostgreSQL, SQS e S3 s?o planejados para fases futuras. ArgoCD permanece
bloqueado pelos achados de seguran?a previamente registrados.

A imagem local `pulumi-lab-reports-api:0.1.0` foi analisada por Trivy e
testada usando o mesmo ID
`sha256:4a42993f46cbe04a18652ac317de8f5e8d959bcccd720f3271d193717d1a1672`.
Foram confirmados endpoints HTTP, corpo excedente, UID 10001, raiz somente
leitura, capabilities removidas e encerramento ap?s SIGTERM.

Os testes locais registraram 13 testes, cobertura de 98,55%, Ruff, Mypy,
Bandit, pip check e pip-audit aprovados. Os 17 testes da infraestrutura
tamb?m passaram. A nova CI prepara uma publica??o separada para o GHCR
por despacho manual na main. A CI remota da branch ainda depende de push
autorizado. A Fase 3A aguarda aprova??o.
