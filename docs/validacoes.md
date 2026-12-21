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

## Reinicializacao em 21/12/2026

- Git: main e origin/main no commit ca0de01; edicao local do Helm preservada (duas replicas, nginx:alpine).
- DNS original 172.22.144.1 nao respondeu. Consultas diretas a 1.1.1.1 e 8.8.8.8 responderam. Configuracao ativa ajustada e generateResolvConf=false acrescentado a /etc/wsl.conf. GitHub HTTP 200, Docker Hub HTTP 401 (desafio de autenticacao esperado), PyPI HTTP 200 e downloads Docker confirmados. Conferir apos a proxima inicializacao planejada do WSL.
- MiniStack saudavel, HTTP 200 em 4567, volumes pulumi-lab-ministack-state e pulumi-lab-ministack-s3 presentes. EKS ACTIVE sem container K3s, diagnostico e status retornaram 1.
- Preview com refresh autenticado no terminal: duas atualizacoes de tags dos NAT Gateways, 30 recursos sem alteracoes. O preview nao reconstitui o K3s ausente.
- Pytest: 17 aprovados, tres avisos de deprecicao. Ruff check e format, ShellCheck, sintaxe Bash, Helm lint/template e configuracao Compose passaram.

### Trivy 0.76.0

Base principal atualizada em 21/12/2026 07:15 UTC, congelada para a comparacao com --skip-db-update. A base Java foi baixada quando exigida pelo analisador.

| Alvo | CRITICAL | HIGH | MEDIUM | LOW | UNKNOWN |
| --- | ---: | ---: | ---: | ---: | ---: |
| nginx/nginx-unprivileged:stable-alpine (Alpine 3.24.4) | 0 | 9 | 7 | 3 | 0 |
| nginx/nginx-unprivileged:stable (Debian 13.8) | 1 | 72 | 170 | 187 | 23 |
| nginx:alpine (imagem atual do chart) | 0 | 9 | 7 | 3 | 0 |
| requirements.txt | 0 | 0 | 0 | 0 | 0 |
| dependencias instaladas (pip freeze) | 0 | 0 | 1 | 0 | 0 |
| configuracao Helm (misconfigurations) | 0 | 3 | 4 | 7 | 0 |

As tres CVEs HIGH do Alpine continuam presentes em busybox, busybox-binsh e ssl_client (nove ocorrencias): CVE-2026-124747, CVE-2026-140044 e CVE-2026-38754. O Debian apresenta CVE-2026-6653 CRITICAL em libxml2 e nenhuma correcao indicada na base. A analise de dependencias instaladas detectou pytest CVE-2025-71176 (MEDIUM; versao corrigida indicada: 9.0.3). O chart apresenta filesystem gravavel e contextos de seguranca ausentes entre as verificacoes HIGH. A imagem definitiva e as dependencias ficaram sem alteracao nesta rodada.

### Recuperação autorizada da stack dev

Em 21/12/2026, a destruição da stack exclusiva pulumi-lab/dev terminou com 32 recursos excluídos. O checkpoint ficou sem recursos AWS e a consulta local ao EKS confirmou ResourceNotFoundException. O preview seguinte planejou 32 criações e o up criou 32 recursos.

O K3s foi recuperado na porta 16446, com kubeconfig exclusivo ~/.kube/pulumi-lab-eks.yaml e contexto pulumi-lab-eks. A primeira tentativa de verificar o node ocorreu antes de seu registro. A verificação posterior confirmou um node Ready, CoreDNS e Local Path Provisioner 1/1, e /readyz ok.

A release Helm lab-web no namespace helm-lab foi instalada na revisão 1, imagem nginx:alpine, duas réplicas Ready, rollout completo, Service ClusterIP e smoke test HTTP 200 com conteúdo NGINX. Os scripts health-check.sh e status.sh retornaram 0. As vulnerabilidades Trivy continuam pendentes.

Preview final com refresh: 32 unchanged, código 0, sem criações, atualizações, exclusões ou substituições planejadas. O refresh exibiu apenas diferenças de outputs do provider.

## Hardening DevSecOps

Em 21/12/2026, a imagem pulumi-lab-nginx:1.0.0 passou no gate com zero HIGH e CRITICAL. O chart passou com zero HIGH e MEDIUM e dois LOW. O Helm lab-web foi atualizado para a revisão 2, com 2/2 réplicas, probes HTTP 200, smoke test HTTP 200 e proteções validadas nos dois contêineres. Os 17 testes Python, Ruff, ShellCheck e sintaxe Bash passaram. Veja [resultados detalhados](devsecops-hardening.md).
