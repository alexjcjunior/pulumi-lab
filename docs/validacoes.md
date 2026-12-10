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
