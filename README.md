[![CI](https://github.com/alexjcjunior/pulumi-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/alexjcjunior/pulumi-lab/actions/workflows/ci.yml)

# Pulumi Lab

Laboratório local de DevOps, SRE e Platform Engineering em desenvolvimento. O projeto exercita infraestrutura como código com Pulumi e TypeScript, validação em duas camadas (API de infraestrutura e API Kubernetes) e recuperação de falhas em um ambiente descartável.

## Arquitetura

O MiniStack simula as APIs AWS usadas pelo Pulumi. A topologia declarada inclui VPC, sub-redes, rotas, Internet Gateway, NAT Gateways, IPs elásticos, security groups, IAM, EKS e Node Group. O K3s roda em um contêiner Docker e oferece uma API Kubernetes que executa workloads. O Node Group simulado representa a configuração de workers na API EKS. O número de nós reais deve ser verificado separadamente com `kubectl get nodes`. O escopo é um laboratório local de host único, com disponibilidade limitada ao host.

```mermaid
flowchart LR
    Pulumi["Pulumi + TypeScript"] -->|"API AWS em localhost:4567"| Mini["MiniStack em Docker"]
    Mini --> Model["Recursos AWS simulados: EC2/VPC, IAM, EKS"]
    Mini --> Volume[("Volumes Docker do MiniStack")]
    Mini -->|"Docker socket"| K3s["K3s em contêiner Docker"]
    Client["kubectl e Helm"] -->|"API Kubernetes"| K3s
    K3s --> Workload["Deployment NGINX + Service ClusterIP"]
```

## Estrutura

| Caminho | Função |
| --- | --- |
| `index.ts` | Ponto de entrada Pulumi e saídas do stack |
| `components/` | Recursos de rede, IAM, segurança e EKS |
| `ministack/docker-compose.yml` | Serviço MiniStack, rede e volumes |
| `helm/nginx/` | Chart NGINX com Deployment e Service |
| `Pulumi.dev.example.yaml` | Configuração reproduzível dos endpoints locais |
| `env.sh` | Endpoints e credenciais fictícias para o laboratório |
| `docs/` | Registro de incidentes e validações |

## Pré-requisitos

- Linux ou WSL com Docker Engine acessível, Docker Compose v2 e Bash.
- Node.js 22 ou superior, npm e Pulumi CLI v3.
- AWS CLI v2, kubectl e Helm 3.
- Porta local `4567` para o MiniStack e portas disponíveis a partir de `16443` para a API do K3s.
- Acesso ao registry npm e às imagens Docker do laboratório. O MiniStack usa o socket do Docker para criar o K3s. Use um host de laboratório dedicado, pois o socket concede controle sobre o daemon Docker.

## Instalação e provisionamento

Em um clone novo, a partir da raiz do projeto:

```bash
npm ci
docker pull ministackorg/ministack@sha256:e4df975ccacaf75363b297cc0aad5770752f99857160b5d4a1a97f8d1554f443
docker compose -f ministack/docker-compose.yml up -d
docker compose -f ministack/docker-compose.yml ps

source ./env.sh
pulumi login --local
pulumi stack init dev
cp -n Pulumi.dev.example.yaml Pulumi.dev.yaml
npx tsc --noEmit
pulumi preview --stack dev --diff
pulumi up --stack dev
```

Em um stack existente, use `pulumi stack select dev` e mantenha o `Pulumi.dev.yaml` local. Forneça ao Pulumi a passphrase local quando solicitada. O backend local padrão usa `~/.pulumi` e as credenciais `test/test` de `env.sh` são exclusivas do simulador. A configuração de exemplo fixa os endpoints em loopback.

## Validação da infraestrutura simulada

```bash
source ./env.sh
aws --endpoint-url "$AWS_ENDPOINT_URL" ec2 describe-vpcs
aws --endpoint-url "$AWS_ENDPOINT_URL" iam get-role --role-name pulumi-eks-cluster-role
aws --endpoint-url "$AWS_ENDPOINT_URL" eks describe-cluster \
  --name pulumi-lab-eks --query 'cluster.{Status:status,Endpoint:endpoint}'
aws --endpoint-url "$AWS_ENDPOINT_URL" eks describe-nodegroup \
  --cluster-name pulumi-lab-eks --nodegroup-name pulumi-lab-workers \
  --query 'nodegroup.status'
```

Verifique a API Kubernetes separadamente, mesmo quando o EKS simulado retornar `ACTIVE`.

## Acesso ao Kubernetes

Execute no mesmo host que roda o Docker. Encontre o contêiner do cluster com `docker ps --format '{{.Names}}' | grep 'ministack-eks-.*pulumi-lab-eks$'` e ajuste `K3S_CONTAINER` se o nome for diferente.

```bash
K3S_CONTAINER=ministack-eks-000000000000-us-east-1-pulumi-lab-eks
K3S_PORT="$(docker port "$K3S_CONTAINER" 6443/tcp | awk -F: '/^127[.]0[.]0[.]1:/ {print $NF; exit}')"
export KUBECONFIG="$HOME/.kube/pulumi-lab.kubeconfig"

(
  set -euo pipefail
  test -n "$K3S_PORT"
  umask 077
  mkdir -p "$HOME/.kube"
  config_tmp="$(mktemp "$HOME/.kube/pulumi-lab.XXXXXXXX")"
  trap 'rm -f "$config_tmp"' EXIT
  docker exec "$K3S_CONTAINER" cat /etc/rancher/k3s/k3s.yaml |
    sed "s|https://127.0.0.1:6443|https://127.0.0.1:${K3S_PORT}|" > "$config_tmp"
  mv -- "$config_tmp" "$KUBECONFIG"
)
kubectl --request-timeout=10s get --raw='/readyz'
kubectl --request-timeout=10s get nodes
```

O kubeconfig contém material de autenticação e deve ficar fora do repositório. Execute novamente a configuração após recriar o cluster para atualizar porta e certificados.

## Helm

```bash
helm lint helm/nginx
helm template nginx helm/nginx
helm upgrade --install nginx helm/nginx --namespace lab --create-namespace
kubectl -n lab rollout status deployment/nginx-nginx --timeout=120s
kubectl -n lab port-forward svc/nginx-nginx 8080:80
```

Com o port-forward ativo, use `curl --fail http://127.0.0.1:8080/` em outro terminal. O chart declara cinco réplicas e um Service ClusterIP.

## Destruir e recriar

Os comandos de destruição removem os recursos do stack e podem apagar os workloads e dados do K3s. Confira o stack e mantenha o MiniStack disponível durante a operação.

```bash
source ./env.sh
pulumi preview --stack dev --destroy --diff
pulumi destroy --stack dev
pulumi preview --stack dev --diff
pulumi up --stack dev
```

Se quiser apenas parar o simulador quando terminar o laboratório, use `docker compose -f ministack/docker-compose.yml stop`. Esse comando conserva os volumes do MiniStack. A recuperação do K3s após desligamento permanece em investigação.

## Roadmap

- Testar o ciclo de desligamento e partida e investigar a persistência do K3s.
- Automatizar verificações da API simulada e do Kubernetes após o provisionamento.
- Adicionar CI para TypeScript, Helm e verificação de segredos.
- Explorar métricas, alertas e objetivos de serviço para o workload do laboratório.

Veja [incidentes e recuperação](docs/incidente-eks-k3s.md) e [validações registradas](docs/validacoes.md).
