[![CI](https://github.com/alexjcjunior/pulumi-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/alexjcjunior/pulumi-lab/actions/workflows/ci.yml)

# Pulumi Lab

Laboratório local de DevOps e SRE para praticar infraestrutura como código, automação operacional, CI e diagnóstico de Kubernetes. O projeto evoluiu de TypeScript para Python no Pulumi e usa Bash para orquestrar tarefas do laboratório.

## Arquitetura

```mermaid
flowchart LR
    GH["GitHub Actions · runner hospedado"] --> CI["Ruff, Pytest, ShellCheck e Helm"]
    CI --> Gate["Docker build e Trivy Security Gate"]
    subgraph Local["WSL2 · execução local"]
        Scripts["Scripts Bash e diagnóstico Python"] --> Pulumi["Pulumi Python · stack dev"]
        Pulumi -->|"APIs em loopback :4567"| Mini["MiniStack · Docker"]
        Scripts -->|"Boto3 e HTTP"| Mini
        Mini --> Sim["VPC, sub-redes, rotas, NAT, IAM e EKS simulados"]
        Mini --> Vol[("Volumes do MiniStack")]
        Mini -.->|"EKS legado e INC-002"| Legacy["K3s gerenciado pelo MiniStack"]
        K3s["K3d dedicado · K3s :16545"] --> K3dVol[("Volume de dados e PVCs")]
        Scripts -->|"Helm e kubectl"| K3s
        Build["Dockerfile NGINX endurecido"] -->|"Import containerd"| K3s
        K3s --> Nginx["NGINX 8080 · Deployment e Service ClusterIP"]
        Nginx -->|"DNS interno · Service e EndpointSlice"| Mini
    end
```

O MiniStack simula as APIs AWS em `127.0.0.1:4567`. O K3d executa o Kubernetes usado pelo Helm em `127.0.0.1:16545`. O registro EKS e o Node Group da stack representam a simulação AWS. Consulte o INC-002 para o histórico do K3s gerenciado pelo MiniStack. O laboratório roda em um único host e o K3d tem um nó.

## Estrutura

| Caminho | Finalidade |
| --- | --- |
| `__main__.py`, `components/*.py` | Programa Pulumi Python, recursos e 27 outputs |
| `ministack/docker-compose.yml`, `env.sh`, `Pulumi.dev.example.yaml` | Simulador, credenciais fictícias e configuração local |
| `docker/nginx/` | Dockerfile NGINX com base fixada e pacotes corrigidos |
| `helm/nginx/` | Chart da aplicação |
| `scripts/`, `tests/` | Rotinas operacionais, diagnóstico e testes |
| `.github/workflows/ci.yml`, `docs/` | CI, decisões técnicas, incidentes e validações |

## Instalação

Requer Linux ou WSL2, Docker com Compose v2, Bash, Python 3.12 com `venv`, Pulumi CLI, Helm 3, kubectl compatível com o K3s v1.35, Trivy e K3d v5.9.0. Instale o binário do K3d no PATH do seu usuário e confira o SHA-256 nos arquivos da release oficial. [K3d v5.9.0](https://github.com/k3d-io/k3d/releases/tag/v5.9.0). No Ubuntu, o pacote `python3-venv` fornece o suporte a `ensurepip`. As portas locais `4567` e `16545` devem estar disponíveis.

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
docker pull ministackorg/ministack@sha256:e4df975ccacaf75363b297cc0aad5770752f99857160b5d4a1a97f8d1554f443
```

Em um ambiente novo, use `pulumi login --local`, `pulumi stack init dev` e `cp -n Pulumi.dev.example.yaml Pulumi.dev.yaml`. Em um ambiente existente, use `pulumi stack select dev` e mantenha o backend e a configuração local. Forneça a passphrase do stack pelo ambiente ou por um arquivo protegido fora do repositório.

## Operação

```bash
./scripts/start-lab.sh
./scripts/status.sh
./scripts/stop-lab.sh --soft
./scripts/start-lab.sh --profile app
./scripts/provision.sh --preview-only
./scripts/stop-lab.sh
```

Confira o plano antes de qualquer aplicação. Em um stack novo, rode `./scripts/provision.sh` em um terminal e confirme a operação quando estiver de acordo com o plano. O Pulumi também apresenta sua confirmação nativa. A aplicação usa o stack `dev` e os endpoints do MiniStack. O script bloqueia a aplicação se detectar EKS `ACTIVE` com Kubernetes indisponível.

`--profile core` liga MiniStack e Kubernetes sem iniciar o NGINX.
`--profile app` inicia suas dependências e o NGINX. `--profile full`
é o padrão. No desligamento, `--profile app` equivale a `--soft`;
`core` e `full` param a aplicação e os dois serviços.

### Kubernetes e Helm

O start cria ou retoma o cluster dedicado, grava o kubeconfig exclusivo e instala a release `lab-web` quando ela ainda não existe. Execute os scripts do ciclo de vida sem `sudo`.

```bash
export LAB_KUBECONFIG="$HOME/.kube/pulumi-lab.yaml"
kubectl --kubeconfig "$LAB_KUBECONFIG" --request-timeout=10s get nodes
./scripts/health-check.sh
./scripts/deploy.sh  # quando quiser aplicar mudanças no chart
kubectl --kubeconfig "$LAB_KUBECONFIG" -n helm-lab port-forward svc/lab-web-nginx 8080:80
```

Com o port-forward ativo, execute `LAB_HTTP_URL=http://127.0.0.1:8080/ ./scripts/health-check.sh` em outro terminal. O start também faz um teste HTTP com um port-forward temporário.

### Scripts e relatórios

| Comando | Resultado |
| --- | --- |
| `start-lab.sh` | Verifica DNS, APIs, imagem local, restaura réplicas e testa HTTP |
| `stop-lab.sh --soft` | Registra réplicas, escala aplicações para zero e encerra port-forwards do lab |
| `stop-lab.sh` | Para K3d e MiniStack, preservando os volumes; transição bloqueada se o K3s legado estiver presente |
| `provision.sh --preview-only` | Valida endpoints locais e exibe o plano mesmo se a API Kubernetes estiver indisponível |
| `deploy.sh` | Confere o endpoint do K3d e aplica a release Helm no namespace `helm-lab`, com gate Trivy, import no containerd e validação do rollout |
| `status.sh` | Mostra estado operacional, réplicas e CPU/RAM do host e contêineres |
| `health-check.sh` | Verifica HTTP do MiniStack, VPCs, estado EKS simulado e prontidão do K3d |

O diagnóstico `.venv/bin/python -m scripts.health` gera JSON em stdout e envia avisos a stderr. Código de saída `0` indica sucesso, `1` indica falha de saúde e `2` indica configuração inválida. `--allow-missing-cluster` aceita apenas a ausência confirmada pela API EKS durante a inicialização. As variáveis disponíveis são `AWS_ENDPOINT_URL`, `AWS_DEFAULT_REGION`, `LAB_EKS_CLUSTER`, `LAB_TIMEOUT` e `LAB_HTTP_URL`. O endpoint AWS aceita somente loopback, com credenciais fictícias, timeouts e proxy desabilitado. Use `health-report.json` ao salvar um relatório local.

Consulte [gerenciamento do laboratório](docs/gerenciamento-laboratorio.md) para os comandos, estados, consumo e limitações do desligamento completo.

Se o EKS estiver `ACTIVE` e o Kubernetes indisponível, consulte o [INC-002](docs/incidente-eks-k3s.md). O diagnóstico informa a inconsistência e não tenta recriar o ambiente.

## Testes e CI

```bash
.venv/bin/python -m compileall -q __main__.py components scripts tests
.venv/bin/ruff check .
.venv/bin/ruff format --check .
.venv/bin/python -m pytest
.venv/bin/shellcheck -x scripts/*.sh
for script in scripts/*.sh; do bash -n "$script"; done
helm lint helm/nginx
helm template lab-web helm/nginx --namespace helm-lab
```

A CI do GitHub executa os checks de código, Helm e o Security Gate Trivy. O gate bloqueia HIGH e CRITICAL no filesystem, imagem e configuração. Veja [hardening e evidências](docs/devsecops-hardening.md). Consulte a [migração](docs/migracao-python.md), os [resultados](docs/validacoes.md) e o [roadmap](ROADMAP.md).

## Prova de conceito da Fase 1A

O cluster `pulumi-lab-poc` é separado do K3d operacional. Sua configuração
está em [k3d/pulumi-lab-poc.yaml](k3d/pulumi-lab-poc.yaml). A validação e
os critérios para a próxima fase estão em [Fase 1A](docs/fase-1a-k3d.md).

## CI e imagem do NGINX

A CI executa testes, lint e Security Gates em pushes da `main` e de
branches feature, PRs com destino à `main` e execuções manuais. O fluxo
GHCR preparado exige despacho manual autorizado na `main`. O chart
continua usando a imagem local por padrão e aceita digest do GHCR quando
disponível. Consulte [Fase 1C](docs/fase-1c-ci-ghcr.md) para validar o
render, publicar e reverter versões.

## Fase 1D — ArgoCD e GitOps

O perfil `gitops` prepara uma instalação não HA do ArgoCD no K3d dedicado.
O bootstrap exige aprovação no gate HIGH/CRITICAL. Os manifests de
`gitops/` definem o AppProject, a Application `lab-web` e a imagem do
GHCR fixada por digest. O modo local continua operando com a imagem
importada. Consulte o [relatório da Fase 1D](docs/fase-1d-argocd-gitops.md)
para o estado da instalação, da segurança e da transferência.
