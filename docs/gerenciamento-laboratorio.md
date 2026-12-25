# Gerenciamento do laboratório

O MiniStack simula AWS em `127.0.0.1:4567`. A aplicação roda no K3d `pulumi-lab`, com um servidor K3s e API em `127.0.0.1:16545`. O volume Docker `pulumi-lab-data` monta `/var/lib/rancher/k3s`, incluindo os dados do cluster e os PVCs da classe `local-path`. O kubeconfig exclusivo fica em `~/.kube/pulumi-lab.yaml`, com permissões `0600`.

## Comandos

```bash
cd ~/pulumi-lab
./scripts/start-lab.sh         # inicia ou retoma o laboratório e testa o NGINX
./scripts/status.sh            # mostra estados, escala e consumo
./scripts/health-check.sh      # verifica AWS simulada e API do K3d
./scripts/stop-lab.sh --soft   # mantém MiniStack e Kubernetes ativos
./scripts/stop-lab.sh         # desliga ambos e preserva os volumes
```

Execute sem `sudo`. Use `--help` para consultar a interface de cada script. Na primeira inicialização, o K3d pode baixar imagens de Docker Hub e GHCR. A importação da aplicação exige os gates Trivy de severidade HIGH/CRITICAL. O DNS segue a configuração do WSL. O start informa problemas de resolução sem interromper a tentativa de usar imagens em cache.

## Parada e retomada

Os scripts registram a escala de Deployments e StatefulSets dos namespaces `helm-lab` e `lab` no arquivo `~/.local/state/pulumi-lab/definitive-lifecycle.tsv`. Um lock impede operações simultâneas. A parada escala os workloads para zero, aguarda e encerra os port-forwards do kubeconfig exclusivo. Se houver HPA nesses namespaces, a parada é bloqueada. O modo completo para primeiro o K3d com `k3d cluster stop` e depois o MiniStack com Compose. A retomada restaura a escala, espera os workloads e faz um teste HTTP pelo Service da aplicação.

| Estado | Significado |
| --- | --- |
| CORE_RUNNING | MiniStack e K3d disponíveis, aplicação ainda desligada. |
| RUNNING | MiniStack e K3d disponíveis, aplicações prontas. |
| SOFT_STOPPED | Serviços disponíveis e aplicações escaladas para zero. |
| STOPPED | Desligamento completo registrado. |
| DEGRADED | API, réplicas ou intenção registrada em estado inesperado. |
| ERROR | Docker ou inspeção dos contêineres indisponível. |

A CPU do WSL é medida em uma janela de um segundo. CPU e memória dos containers são amostras de `docker stats`. Outros processos do WSL também afetam o consumo total do host.

## INC-002 e recuperação

A imagem MiniStack instalada pode remover o K3s que ela gerencia e seus volumes anônimos. A simulação pode manter o registro EKS como `ACTIVE` mesmo sem a API Kubernetes. A transição do MiniStack é bloqueada se os scripts identificarem o K3s legado ou recursos sujeitos à limpeza. Nesse caso, consulte [INC-002](incidente-eks-k3s.md) e use `status.sh` para identificar o serviço afetado. O K3d tem volume próprio e seu ciclo de vida é independente. As rotinas de start/stop preservam a stack Pulumi e o kubeconfig legado.

Para problemas com o K3d, consulte `status.sh` e `health-check.sh`. Se o node estiver ausente e houver um volume ou estado local anterior, o start interrompe a criação automática. A recuperação da infraestrutura legada com Pulumi exige autorização separada.

## Perfis e integração

- `start-lab.sh --profile core` inicia a infraestrutura. Se o NGINX já estiver ativo, preserva seu estado.
- `start-lab.sh --profile app` garante o core e inicia ou restaura o NGINX. O perfil `full` faz o mesmo enquanto estes forem os únicos componentes.
- `stop-lab.sh --profile app` e `stop-lab.sh --soft` pausam a aplicação. `stop-lab.sh`, `--profile full` e `--profile core` também desligam K3d e MiniStack, nessa ordem.
- O endpoint privado é `http://ministack.pulumi-lab-system.svc.cluster.local:4566`. A inicialização reconcilia o EndpointSlice a partir do endereço atual do container verificado na rede `pulumi-lab-network`.
- O K3d operacional anterior `pulumi-lab-k3d` e a PoC `pulumi-lab-poc` retêm seus volumes e contextos.

Consulte [Fase 1B](fase-1b-migracao-k3d.md) para os testes do cluster definitivo.

## Histórico do K3d operacional anterior em 25/12/2026

K3d v5.9.0, K3s v1.35.5 e kubectl v1.34.0 no WSL. O MiniStack voltou a listar
duas VPCs simuladas. A release `lab-web` restaurou duas réplicas, a API retornou
`/readyz` e o NGINX respondeu HTTP 200 após a retomada. A parada parcial
repetida manteve a escala de recuperação em duas réplicas. Dois ciclos completos
preservaram o PVC `pulumi-lab-lifecycle-test/lifecycle-proof`, o PV e o arquivo
marcador lido após remontar o PVC. O K3d removeu o pod avulso na parada.
O teste recriou somente esse pod para ler o PVC e o removeu ao final.
O segundo ciclo também encerrou o port-forward de teste e confirmou que o
contêiner do `devops-lab` manteve o ID e o horário de início.

| Métrica | Antes do stop parcial | Depois do stop parcial | Antes do stop completo | Depois do stop completo |
| --- | ---: | ---: | ---: | ---: |
| RAM WSL usada (MiB) | 2478 | 2479 | 2618 | 2031 |
| RAM MiniStack (MiB) | 83,24 | 83,25 | 83,36 | parado |
| RAM K3d (MiB) | 518,6 | 497,9 | 522,1 | parado |
| CPU WSL (%) | 20,9 | 12,7 | 21,6 | 3,9 |
| CPU K3d (%) | 7,05 | 8,83 | 6,77 | parado |

A parada completa retirou cerca de 605 MiB de uso dos dois containers
na amostra. O DNS do WSL precisou de ajuste temporário para baixar as imagens
do K3d e atualizar a base do Trivy. O gate HIGH/CRITICAL da imagem e do chart
passou. O lint do Helm, ShellCheck e Ruff passaram, assim como os 17 testes
Pytest (três avisos de depreciação).

## Histórico do runtime legado em 21/12/2026

Medições instantâneas do primeiro ciclo.

| Métrica | Antes | Após stop --soft | Após start |
| --- | ---: | ---: | ---: |
| Réplicas NGINX | 2 | 0 | 2 |
| RAM WSL usada (MiB) | 2565 | 2545 | 2588 |
| RAM MiniStack (MiB) | 87,92 | 87,92 | 87,95 |
| RAM K3s (MiB) | 623,9 | 597,9 | 630,4 |
| CPU WSL (%) | 2,3 | 7,8 | 3,1 |
| CPU K3s (%) | 6,47 | 13,09 | 4,43 |

O K3s reduziu 26 MiB na amostra após a escala para zero. A CPU é variável e as amostras incluem atividade do host e reconciliação Kubernetes. O teste não demonstra redução permanente de CPU.

Foram executadas duas rodadas de dois stops parciais consecutivos, preservando o registro de duas réplicas, e dois starts consecutivos. Um port-forward de teste foi encerrado pelo stop. A restauração retornou RUNNING, com duas réplicas disponíveis e HTTP 200. A validação de bloqueio do modo completo retornou 3 com o K3s preservado. O desligamento completo real ficou fora do teste por decisão de preservar os volumes.

## Cluster de prova de conceito

A Fase 1A usa `pulumi-lab-poc`, configuração em `k3d/pulumi-lab-poc.yaml`
e kubeconfig em `~/.kube/pulumi-lab-poc.yaml`. O volume de teste é
`pulumi-lab-poc-data`. Para operar a PoC, use `k3d cluster start pulumi-lab-poc`
e `k3d cluster stop pulumi-lab-poc`. Os scripts do laboratório continuam
direcionados ao K3d operacional. Veja as [evidências](fase-1a-k3d.md).

## Perfil GitOps e transferência de autoridade

`start-lab.sh --profile gitops` inicia o core e prepara o ArgoCD mediante
os Security Gates. `full` inicia a aplicação com a autoridade existente.
Com a Application presente, o start consulta sync e health no ArgoCD e
o deploy via Helm CLI é bloqueado. Em modo local, `app` continua
restaurando a imagem importada.

O stop completo preserva a contagem declarada no Git quando a autoridade é
do ArgoCD e para K3d e MiniStack. A parada parcial com `--soft`/perfil
`app` fica reservada ao modo local. Para suspender novas reconciliações
use `./scripts/app-mode.sh pause`; para retomá-las use `resume`.
Essas operações não alteram a escala do NGINX.

Use `app-mode.sh status` para consultar a autoridade,
`app-mode.sh gitops` para ativá-la depois da publicação na `main` e
`app-mode.sh local` para desanexar a Application sem cascata e voltar
ao Helm CLI. Consulte o [runbook](runbooks/argocd-troubleshooting.md).
