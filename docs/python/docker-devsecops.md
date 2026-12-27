# Docker e DevSecOps da Reports API

O Dockerfile usa a imagem oficial Python 3.12 Alpine fixada por digest.
A op??o foi validada com as wheels musllinux das depend?ncias e passou no
gate. A primeira tentativa com Debian slim apresentou HIGH sem corre??o
informada na base Trivy consultada. O uso de Alpine exige verificar a
compatibilidade de bibliotecas nativas em futuras atualiza??es.

FROM define a base. WORKDIR seleciona o diret?rio de trabalho. COPY leva
o lock para o est?gio builder e depois copia somente a venv e o aplicativo.
RUN instala depend?ncias e cria a identidade. USER seleciona UID/GID
10001. EXPOSE documenta a porta 8080. CMD inicia Uvicorn em formato exec,
permitindo que o processo receba SIGTERM diretamente. Um ENTRYPOINT pode
definir um execut?vel fixo; neste projeto CMD fornece o comando completo.

Multi-stage separa instala??o e execu??o. O cache reutiliza camadas quando
seus arquivos de entrada n?o mudam. .dockerignore impede o envio da .venv
do host e dos testes para o contexto. requirements-runtime.lock fixa
depend?ncias transitivas de runtime; requirements.lock inclui as ferramentas
de desenvolvimento. Uma tag ? um nome mut?vel. O digest identifica conte?do.

O container roda como usu?rio n?o root, com raiz somente leitura,
capabilities removidas e no-new-privileges. Trivy avalia depend?ncias,
imagem e configura??es. O gate retorna erro para HIGH/CRITICAL. SIGTERM
permite ao Uvicorn aguardar requisi??es e executar o lifespan antes de sair.

```bash
cd apps/reports
docker build -t pulumi-lab-reports-api:0.1.0 .
docker run -d --name reports-local --read-only --cap-drop ALL \
  --security-opt no-new-privileges --cpus 0.5 --memory 256m \
  -p 127.0.0.1:8080:8080 pulumi-lab-reports-api:0.1.0
curl http://127.0.0.1:8080/health/ready
docker stop -t 25 reports-local
docker rm reports-local
```

Os relat?rios armazenados em mem?ria s?o perdidos quando o container ?
reiniciado. A API ainda n?o implementa autentica??o e destina-se ao uso local.

## Exerc?cios

1. Identifique a camada alterada ao modificar apenas o c?digo.
2. Explique o efeito de remover COPY da venv no est?gio final.
3. Consulte a diferen?a entre tag e digest.
4. Teste o endpoint de readiness em loopback.
5. Observe os logs de shutdown ap?s docker stop.

## Respostas

1. A camada COPY do aplicativo ? reconstru?da; o builder pode usar cache.
2. O runtime n?o encontra as bibliotecas instaladas no builder.
3. A tag pode mudar de conte?do. O digest identifica um conte?do espec?fico.
4. A resposta esperada ? HTTP 200 enquanto a aplica??o estiver pronta.
5. O Uvicorn registra o encerramento da aplica??o e do processo.
