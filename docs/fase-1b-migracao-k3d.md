# Fase 1B — Migração para K3d independente

## Decisão e limites

O cluster `pulumi-lab` executa os workloads locais. O MiniStack continua a
servir AWS simulada, com Kubernetes e AWS operados em ciclos separados.
O INC-002 foi contornado na arquitetura. A persistência do K3s gerenciado
pelo MiniStack continua uma limitação. EKS, Node Group, rede e IAM simulados
permanecem na stack `dev` com 33 recursos. Não houve aplicação Pulumi.

O arquivo [k3d/pulumi-lab.yaml](../k3d/pulumi-lab.yaml) fixa K3s
`v1.35.5-k3s1`, um servidor, zero agentes, API `127.0.0.1:16545`,
kubeconfig `~/.kube/pulumi-lab.yaml` e volume `pulumi-lab-data`
em `/var/lib/rancher/k3s`. Traefik, ServiceLB, metrics-server e
load balancer do K3d estão desabilitados. O contexto global, o Kind
`devops-lab`, a PoC `pulumi-lab-poc` e o K3d anterior `pulumi-lab-k3d`
mantêm identidades próprias. [Configuração oficial do K3d](https://k3d.io/stable/usage/configfile/).

## Ambiente e topologia

- Ubuntu 24.04.5 no WSL2, Docker Engine 29.10.1, K3d 5.9.0, K3s
  1.35.5+k3s1, kubectl 1.34.0, Helm 3.19.0, Pulumi 3.279.0, Trivy 0.76.0.
- Branch `feature/devsecops-hardening` com alterações locais preexistentes
  da Fase 1A e do lifecycle, preservadas. Discos com 18 GiB usados e 938 GiB
  livres na inspeção inicial. WSL com 1982 MiB de RAM usada antes do start.
- O MiniStack mantém `127.0.0.1:4567` para o host. O nó K3d e o servidor
  MiniStack compartilham `pulumi-lab-network`. O Service sem seletor
  `ministack.pulumi-lab-system.svc.cluster.local:4566` e o EndpointSlice
  apontam para o destino do simulador por IP descoberto pelo Docker em cada start.
  Os clientes usam o nome do Service. Se o container mudar de IP fora do
  lifecycle, execute `start-lab.sh --profile core` para reconciliar.
  O desenho usa uma bridge privada do projeto; é um laboratório de host
  único, sem isolamento de rede equivalente ao de uma plataforma de produção.
- A consulta EC2 da validação executa pelo endpoint privado, sem proxy
  nem fallback para AWS. O CoreDNS em `10.43.0.10` resolveu o Service
  em `10.43.63.72`. O NGINX alcançou HTTP e `DescribeVpcs` a partir do
  pod; o host confirmou duas VPCs simuladas e EKS `ACTIVE`.

## Aplicação e operação

A imagem `pulumi-lab-nginx:1.0.0` foi importada via `k3d image import`
após os gates da imagem e do chart, e instalada como `lab-web` em
`helm-lab`. Rollout 2/2, HTTP 200, UID/GID 101, zero reinícios nos pods
verificados. Os logs registraram respostas HTTP 200 ao kube-probe.
O chart preserva startup, readiness e liveness probes, requests/limits,
porta 8080 e Service 80. O pod executa com Seccomp RuntimeDefault,
capabilities removidas e root filesystem somente leitura.

`start-lab.sh --profile core` prepara MiniStack, K3d e o endpoint.
`--profile app` e o padrão `full` também iniciam ou restauram o NGINX.
`stop-lab.sh --profile app` e `--soft` preservam o core. Os demais modos
param a aplicação e depois, em sequência, K3d e MiniStack. O estado, o
kubeconfig e os volumes são preservados. O start continua recusando a criação
automática quando o node estiver ausente e o volume ou o estado local já existirem.
`data`, `gitops` e `monitoring` permanecem planejados.

## DNS do WSL

O Windows resolveu oito registros IPv4 do Docker Hub. A interface Ethernet tinha um servidor DNS e o perfil Windows não possuía `.wslconfig`. No WSL, `generateResolvConf=false`
permanece em `/etc/wsl.conf`; `/etc/resolv.conf` aponta ao stub do
systemd-resolved. Os upstreams 1.1.1.1 e 8.8.8.8 ainda eram os do ajuste
temporário anterior. Na falha anterior, o stub estava disponível, mas a
interface eth0 não tinha upstream. O Docker gerou o resolv.conf do nó
a partir de `/run/systemd/resolve/resolv.conf`, anunciando o DNS interno
da bridge e os mesmos servidores externos. Não havia override DNS no
container e a resolução do Docker Hub funcionou no nó.

Para uma correção persistente, testar o DNS tunneling nativo do WSL com
`dnsTunneling=true` e geração de resolv.conf habilitada. Antes de aplicar,
conferir se a distro ainda usa o symlink do stub e planejar a migração para
o arquivo gerado pelo WSL. Validar Windows, WSL, container Docker e pod
após uma janela de reinício autorizada. Se houver política que impeça o
túnel, configurar os DNS upstream da interface via gerenciador de rede
do Linux, com servidores autorizados, em vez de depender de um
`resolvectl dns` temporário. A Fase 1B não modificou nem reiniciou o WSL.
[Configuração do WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) · [DNS no WSL](https://learn.microsoft.com/en-us/windows/wsl/networking) · [DNS em redes Docker](https://docs.docker.com/engine/network/).

## Validações locais e gates

- Pytest: 17 aprovados e três avisos. Ruff Check, Ruff Format Check (15
  arquivos), sintaxe Bash, Helm Lint e Helm Template passaram.
- ShellCheck sinalizou inicialmente uma expressão Go em aspas simples.
  A anotação localizada documenta que o Docker interpreta as variáveis.
  O novo ShellCheck passou.
- Trivy HIGH/CRITICAL aprovou imagem, configuração Helm e manifesto
  renderizado. A varredura de filesystem da árvore local inteira saiu
  com código 1 por quatro detecções Azure SAS, todas em dois arquivos
  da instalação local ignorada de `pulumi_aws` em `.venv` (fonte e
  bytecode). A varredura equivalente da árvore de arquivos rastreados ou
  candidatos ao Git saiu com código 0, zero segredos e zero vulnerabilidades.
  Nenhum valor detectado foi incluído no relatório e o workflow permaneceu intacto.
- O gate de vulnerabilidades do inventário `pip freeze` reconheceu 34 pacotes e não reportou HIGH/CRITICAL.

## Dois ciclos completos em 25/12/2026

Os dois ciclos executaram `./scripts/stop-lab.sh` e
`./scripts/start-lab.sh`. Em cada ciclo, os dois containers saíram de
execução e `/readyz` ficou indisponível. A retomada devolveu o node Ready,
`/readyz` OK, NGINX 2/2 com zero reinícios, HTTP 200 e acesso ao EC2
simulado. O teste inicial de verificação dos pods foi repetido com o
seletor correto do chart, `app=lab-web-nginx`.

A carga de prova foi criada a partir de
[manifesto de persistência](../k3d/persistence-test.yaml), no namespace
`persistence-1b`. O Deployment de prova foi escalado para zero após os
testes, mantendo dados e PVC para futuras verificações.

| Identidade | Valor mantido |
| --- | --- |
| UID do namespace kube-system | `af3b2e3d-e367-45a6-9e98-fb6573ca31d3` |
| UID do Deployment de prova | `769e7025-216b-4228-8e28-c6eb745f797d` |
| UID do PVC | `3403ade8-86ed-41cb-9c42-3e29ed12f60f` |
| PV | `pvc-3403ade8-86ed-41cb-9c42-3e29ed12f60f` |
| SHA-256 do arquivo, ciclo 1 | `3c65a950f539934e5a09854ac0c8eff3a0f7c0da12275ea26dd07ef80b598e97` |
| SHA-256 do arquivo, ciclo 2 | `ac1edda3e4dd848c1170ce8df1068b3d8c419cfb198afb59196c8a3e37c71b85` |

Os hashes dos arquivos foram calculados dentro do pod antes e depois de
cada parada. O hash do kubeconfig exclusivo, o hash do kubeconfig global,
o hash da exportação Pulumi (sem imprimir o estado), e o ID e horário de
início do container Kind permaneceram iguais.

| Cenário | CPU WSL | RAM WSL (MiB) | CPU K3d | RAM K3d (MiB) | RAM MiniStack (MiB) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Core após a primeira criação | 20,6% | 2428 | 14,40% | 327,2 | 60,66 |
| Ciclo 1 antes | 6,3% | 2577 | 7,76% | 522,9 | 61,04 |
| Ciclo 1 parado | 3,6% | 2066 | 0 | 0 | 0 |
| Ciclo 1 retomado | 4,6% | 2583 | 5,57% | 418,1 | 60,69 |
| Ciclo 2 antes | 5,5% | 2580 | 6,80% | 441,4 | 60,79 |
| Ciclo 2 parado | 4,2% | 2051 | 0 | 0 | 0 |
| Ciclo 2 retomado | 4,1% | 2566 | 7,39% | 430,2 | 60,68 |

O desligamento final foi repetido com sucesso e `status.sh` confirmou `STOPPED`. A PoC e o K3d anterior continuaram desligados, e os três volumes K3d permaneceram presentes.

CPU WSL amostrada em um segundo. Métricas de containers vieram de
`docker stats --no-stream`. Os zeros correspondem a containers parados.
A CPU observada varia com a reconciliação e outros processos do WSL.

## Alterações e próximos passos

Configuração definitiva em `k3d/pulumi-lab.yaml`; ajustes em `scripts/start-lab.sh`,
`stop-lab.sh`, `status.sh`, `health-check.sh`, `deploy.sh`, `common.sh` e
`lifecycle.sh`. Atualizados README, ROADMAP, arquitetura, capacidade,
gerenciamento, incidente INC-002 e ADR-001. O código Pulumi, o Dockerfile
endurecido, o chart e o workflow mantiveram o conteúdo anterior.

A correção persistente do DNS depende de uma janela de manutenção para
validar a solução após reiniciar o WSL. A Fase 1C, GHCR e ArgoCD dependem
de autorização. Sugestão de commit:

```text
feat: migrate Pulumi Lab workloads to standalone K3d
```
