# Validações do laboratório

Execução em 10 de dezembro de 2026, no Ubuntu 24.04 via WSL.

| Verificação | Resultado observado |
| --- | --- |
| `npx tsc --noEmit` | Código de saída 0. O ambiente existente usava Node.js 18.19.1. O SDK Pulumi instalado declara Node.js 22 ou superior, adotado como pré-requisito de instalação. |
| `helm lint helm/nginx` | Um chart validado e zero falhas. O Helm sugeriu adicionar um ícone ao chart. |
| `helm template nginx helm/nginx` | Renderizou um Service ClusterIP e um Deployment de cinco réplicas com a imagem `nginx:alpine`. |
| `docker compose -f ministack/docker-compose.yml config --quiet` | Código de saída 0. |
| AWS CLI com endpoint local | A consulta retornou duas VPCs com estado `available`. O EKS e o Node Group retornaram `ACTIVE`. |
| Kubernetes via porta local do contêiner | `/readyz` retornou `ok`. `kubectl get nodes` retornou um nó de plano de controle `Ready`, versão `v1.31.4+k3s1`. |
| Git | Histórico inicial vazio. As regras de ignore foram verificadas para dependências, estado, backups, kubeconfig, credenciais, logs, stack local e JSON de preview. |

Os resultados descrevem o ambiente já existente no momento da verificação. Instalação em clone limpo, provisionamento, implantação do chart e recriação após desligamento ficaram fora desta rodada.

## Migração Python e Bash

| Verificação | Resultado |
| --- | --- |
| Python 3.12.3 | Compilação e importações passaram. |
| Ruff 0.14.10 | Lint e verificação de formato passaram. |
| Pytest 8.4.2 | 17 testes com mocks passaram. Os SDKs emitiram três avisos de depreciação. |
| ShellCheck 0.11.0 e Bash 5.2.21 | Análise e sintaxe passaram nos sete scripts shell. |
| Helm 3.19.0 | Lint passou com sugestão de ícone. O template renderizou um Deployment e um Service. |
| Docker Compose e Git | Configuração Compose e verificação de whitespace passaram. |
| Health check real | Código 1 com o MiniStack parado. As consultas AWS falharam por indisponibilidade do endpoint e o K3s do stack estava ausente. |
| Pulumi 3.279.0 e AWS 7.55.0 | Preview da stack real bloqueado pela passphrase. O comparativo offline encontrou os mesmos 31 URNs AWS e 27 nomes de outputs e duas diferenças de tags anteriores à migração. |

Os checks da CI foram reproduzidos localmente para Python, Bash e Helm. Nenhum run novo foi disparado no GitHub.

## Fechamento da migração

O preview validado pelo responsável pelo laboratório apresentou 2 atualizações de tags Name dos NAT Gateways e 30 recursos sem alterações, sem criação, exclusão ou substituição. Nesta sessão, uma nova tentativa não produziu plano por falta da passphrase da stack.

Compilação e imports Python, Ruff, 17 testes Pytest, ShellCheck, sintaxe Bash, Compose, Helm lint e Helm template passaram. O Pytest registrou três avisos de depreciação. O lint do Helm sugeriu um ícone. O template local refletiu a edição já existente de duas réplicas.

No diagnóstico real, o MiniStack respondeu HTTP 200 e reportou duas VPCs. O EKS retornou ACTIVE, mas o contêiner K3s correspondente não estava em execução. O script identificou o cenário do INC-002 e saiu com código 1. A infraestrutura permaneceu sem alterações.
