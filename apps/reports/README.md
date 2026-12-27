# Reports API

Execute com `.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8080`.
Acesse `/docs`. A aplica??o n?o implementa autentica??o ou autoriza??o e deve
ser usada apenas localmente. O reposit?rio em mem?ria perde dados ao
reiniciar e n?o ? compartilhado entre processos ou r?plicas.

A requisi??o passa pelo limitador ASGI e chega ao router FastAPI. O Pydantic
valida e converte a entrada antes de chamarmos o reposit?rio pela inje??o de
depend?ncias. O lock impede que threads executem acessos simult?neos ao mapa.
Os valores retornados s?o modelos imut?veis. O lifespan cria o reposit?rio,
ativa readiness e desativa readiness durante o encerramento.

Fun??es s?ncronas s?o executadas pela infraestrutura de threads do FastAPI.
O middleware ass?ncrono aguarda eventos de rede sem ocupar uma thread durante
a espera. Os testes usam TestClient, criam aplica??es isoladas e verificam
endpoints, erros e concorr?ncia.

Exerc?cios: 1. Valide nomes repetidos. 2. Ordene a listagem por data.
3. Teste duas aplica??es independentes. 4. Adicione filtro por tipo.
5. Documente o comportamento ao atingir o limite do corpo. Analise os
requisitos antes de implementar qualquer altera??o.


## Execu??o e testes

```bash
cd apps/reports
python -m pip install -r requirements.lock
python -m uvicorn app.main:app --host 127.0.0.1 --port 8080
```

Em outro terminal:

```bash
curl http://127.0.0.1:8080/health/live
curl http://127.0.0.1:8080/health/ready
curl -X POST http://127.0.0.1:8080/api/v1/reports -H 'Content-Type: application/json' -d '{"name":"exemplo","type":"csv"}'
curl http://127.0.0.1:8080/api/v1/reports
```

Consulte `/docs` para a interface Swagger. `REPORTS_MAX_BODY_BYTES` define
o limite entre 1 e 1048576 bytes. O padr?o ? 65536.

## Opera??o e confiabilidade

SIGTERM pede encerramento controlado. O Uvicorn encerra a aceita??o de
novas conex?es, aguarda requisi??es ativas e executa a sa?da do lifespan.
SIGKILL encerra imediatamente o processo e n?o permite esse trabalho.
No Kubernetes, configure tempo de t?rmino suficiente para as requisi??es
e para o lifespan finalizarem antes do encerramento for?ado.

ASGI define eventos entre servidor e aplica??o. Um corpo pode chegar em
v?rios eventos HTTP, inclusive sem Content-Length. O middleware soma os
bytes recebidos e retorna 413 ao ultrapassar o limite. Em SRE, vale testar
tamb?m a desconex?o do cliente e observar lat?ncia e taxa de rejei??o.

O lock protege o dicion?rio contra acesso simult?neo por threads. Ele n?o
compartilha o armazenamento entre processos. Modelos imut?veis evitam que
um chamador altere registros fora da se??o protegida. Cobertura indica
quais linhas passaram pelos testes. Cen?rios, verifica??es e limites
avaliados determinam a qualidade desses testes.


## Container

O Dockerfile multi-stage usa Python 3.12 Alpine com base por digest,
`requirements-runtime.lock` e UID/GID 10001. Consulte o
[guia Docker e DevSecOps](../../docs/python/docker-devsecops.md) para build,
execu??o com filesystem somente leitura, teste HTTP e parada.
