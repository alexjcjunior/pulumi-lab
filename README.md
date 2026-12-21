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
        Mini -->|"Docker socket"| K3s["K3s · API Kubernetes"]
        Scripts -->|"Helm e kubectl"| K3s
        Build["Dockerfile NGINX endurecido"] -->|"Import containerd"| K3s
        K3s --> Nginx["NGINX 8080 · Deployment e Service ClusterIP"]
    end
```

O MiniStack simula as APIs AWS. O K3s roda em um contêiner de verdade e é onde o Helm implanta o NGINX. O Node Group simulado representa configuração da API EKS. A quantidade de nós do K3s deve ser verificada com `kubectl get nodes`. O laboratório tem escopo local de host único.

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

Requer Linux ou WSL2, Docker com Compose v2, Bash, Python 3.12 com `venv`, Pulumi CLI, Helm 3, kubectl e Trivy. No Ubuntu, o pacote `python3-venv` fornece o suporte a `ensurepip`. A porta do MiniStack é `4567` no host e o K3s usa uma porta local atribuída a partir de `16443`. O MiniStack monta o socket do Docker para criar o contêiner K3s.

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
./scripts/provision.sh --preview-only
```

Confira o plano antes de qualquer aplicação. Em um stack novo, rode `./scripts/provision.sh` em um terminal e confirme a operação quando estiver de acordo com o plano. O Pulumi também apresenta sua confirmação nativa. A aplicação usa o stack `dev` e os endpoints do MiniStack. O script bloqueia a aplicação se detectar EKS `ACTIVE` com Kubernetes indisponível.

### Kubernetes e Helm

Identifique o contêiner K3s e a porta exposta no host. O valor de `K3S_CONTAINER` abaixo corresponde à conta fictícia padrão. Ajuste-o conforme a saída do Docker.

```bash
docker ps --format '{{.Names}}' | grep 'ministack-eks-.*pulumi-lab-eks$'
K3S_CONTAINER=ministack-eks-000000000000-us-east-1-pulumi-lab-eks
K3S_PORT="$(docker port "$K3S_CONTAINER" 6443/tcp | awk -F: '/^127[.]0[.]0[.]1:/ {print $NF; exit}')"
export LAB_KUBECONFIG="$HOME/.kube/pulumi-lab-eks.yaml"
(
  set -euo pipefail
  test -n "$K3S_PORT"
  umask 077
  mkdir -p "$HOME/.kube"
  config_tmp="$(mktemp "$HOME/.kube/pulumi-lab.XXXXXXXX")"
  trap 'rm -f "$config_tmp"' EXIT
  docker exec "$K3S_CONTAINER" cat /etc/rancher/k3s/k3s.yaml |
    sed "s|https://127.0.0.1:6443|https://127.0.0.1:${K3S_PORT}|" > "$config_tmp"
  mv -- "$config_tmp" "$LAB_KUBECONFIG"
)
kubectl --kubeconfig "$LAB_KUBECONFIG" --request-timeout=10s get nodes
docker build -t pulumi-lab-nginx:1.0.0 docker/nginx
./scripts/deploy.sh
kubectl --kubeconfig "$LAB_KUBECONFIG" -n helm-lab port-forward svc/lab-web-nginx 8080:80
```

Com o port-forward ativo, execute `LAB_HTTP_URL=http://127.0.0.1:8080/ ./scripts/health-check.sh` em outro terminal. Gere novamente o kubeconfig quando porta ou certificados mudarem.

### Scripts e relatórios

| Comando | Resultado |
| --- | --- |
| `start-lab.sh` | Sobe o MiniStack com Compose sem recriar contêiner existente e aguarda os checks |
| `stop-lab.sh` | Pede confirmação e para o serviço, preservando os volumes |
| `provision.sh --preview-only` | Valida endpoints locais e exibe o plano mesmo se a API Kubernetes estiver indisponível |
| `deploy.sh` | Confere a porta do K3s e aplica a release Helm no namespace `helm-lab`, com gate Trivy, import no containerd e validação do rollout |
| `status.sh` | Lista contêineres, portas e stacks e executa os checks |
| `health-check.sh` | Verifica HTTP do MiniStack, VPCs, estado EKS, prontidão do K3s e HTTP da aplicação quando configurado |

O diagnóstico `.venv/bin/python -m scripts.health` gera JSON em stdout e envia avisos a stderr. Código de saída `0` indica sucesso, `1` indica falha de saúde e `2` indica configuração inválida. `--allow-missing-cluster` aceita apenas a ausência confirmada pela API EKS durante a inicialização. As variáveis disponíveis são `AWS_ENDPOINT_URL`, `AWS_DEFAULT_REGION`, `LAB_EKS_CLUSTER`, `LAB_TIMEOUT` e `LAB_HTTP_URL`. O endpoint AWS aceita somente loopback, com credenciais fictícias, timeouts e proxy desabilitado. Use `health-report.json` ao salvar um relatório local.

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
