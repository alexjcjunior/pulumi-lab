# Fase 1A — Evidências do K3d

## Diagnóstico de 25/12/2026

- Branch `feature/devsecops-hardening` no commit `3643ab2`, no mesmo SHA do remoto. Havia alterações locais de lifecycle e System Design, preservadas durante a prova.
- WSL 3.0.5.0, Ubuntu 24.04.5 LTS, Docker Engine 29.10.1, K3d 5.9.0, K3s 1.35.5+k3s1, kubectl 1.34.0, Helm 3.19.0 e Pulumi 3.279.0. O K3d oficial já estava instalado. A criação, os ciclos e o uso em Docker passaram, e kubectl está a uma versão minor do servidor. [K3d v5.9.0](https://github.com/k3d-io/k3d/releases/tag/v5.9.0) · [Compatibilidade do Kubernetes](https://kubernetes.io/releases/version-skew-policy/).
- Stack local `dev` registrou 33 recursos no início e no fim. O MiniStack começou parado e voltou a responder com duas VPCs e EKS simulado `ACTIVE`. O K3d operacional existente ficou parado e o Kind `devops-lab-control-plane` manteve ID e horário de início durante os ciclos.
- Disco WSL com 18 GiB usados e 939 GiB disponíveis. Docker reportou 3,409 GB de imagens, 158,6 MB de containers, 5,247 GB em volumes locais e 405,8 MB de cache de build. A RAM usada no host antes da PoC era de aproximadamente 1943 MiB.
- `generateResolvConf=false` permanece em `/etc/wsl.conf`. O arquivo `/etc/resolv.conf` aponta para o stub do systemd-resolved. Na falha anterior, `resolvectl status eth0` mostrou ausência de servidor upstream e a consulta falhou por falta de nameserver. O ajuste anterior via `resolvectl dns eth0` continuava ativo nesta sessão (1.1.1.1, 8.8.8.8) e `getent` resolveu GitHub. Não existe `.wslconfig` de usuário. A investigação desta fase não alterou arquivos do sistema nem reiniciou o WSL. Após um próximo reboot autorizado, verificar a origem do upstream. Se for adotado DNS tunneling do WSL, revisar a geração de resolv.conf, que precisa estar habilitada para o túnel. [Configuração avançada do WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) · [Rede no WSL](https://learn.microsoft.com/en-us/windows/wsl/networking).

## Configuração

O [arquivo da PoC](../k3d/pulumi-lab-poc.yaml) define K3s fixado em
`v1.35.5-k3s1`, um servidor, zero agentes, API exclusiva em
`127.0.0.1:16544` e volume Docker `pulumi-lab-poc-data` montado em
`/var/lib/rancher/k3s`. O volume cobre o datastore e o armazenamento
`local-path`. Load balancer, Traefik, ServiceLB e metrics-server estão
desabilitados. O kubeconfig exclusivo é `~/.kube/pulumi-lab-poc.yaml` (0600),
sem alteração de contexto padrão. [Configuração do K3d](https://k3d.io/stable/usage/configfile/).

O [manifesto do teste](../k3d/persistence-test.yaml) cria Namespace,
Deployment, Service ClusterIP, ConfigMap e PVC de 16 MiB. Foi importada a
imagem endurecida local `pulumi-lab-nginx:1.0.0`, sem alteração no Dockerfile,
chart ou workflow.

## Persistência comprovada

Os dois ciclos passaram com `k3d cluster stop/start pulumi-lab-poc`. Durante
a parada o servidor Docker ficou inativo e `/readyz` indisponível. Após
cada retomada, o mesmo kubeconfig funcionou, o node voltou a `Ready`,
`/readyz` retornou `ok`, o rollout concluiu e o Deployment recuperou a réplica.

- UID do namespace `kube-system`: `b4ecdebf-b886-4212-92ce-7e95aaa28456`.
- UID do Deployment: `23cf0d76-0606-4386-8b0f-7e765c8573b0`.
- UID do PVC: `d6e6c3e2-7f64-4ef2-9e9c-0e38c6b8e0e6`. PV: `pvc-d6e6c3e2-7f64-4ef2-9e9c-0e38c6b8e0e6`.
- O arquivo `marker.txt` com valor `pulumi-poc-1798230714` foi gravado antes do primeiro ciclo e lido via `kubectl exec` e por HTTP 200 após cada retomada. O HTTP também retornou o valor esperado do ConfigMap em `/check.txt`. Os UIDs, o nome do PV e o hash do kubeconfig coincidiram nas comparações.

| Ciclo | Momento | CPU WSL (%) | RAM WSL (MiB) | CPU PoC (%) | RAM PoC (MiB) | RAM MiniStack (MiB) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Antes | 4,4 | 2500 | 6,81 | 493,3 | 60,63 |
| 1 | Parado | 3,0 | 2099 | 0 | 0 | 60,64 |
| 1 | Retomado | 5,7 | 2458 | 5,85 | 393,6 | 60,66 |
| 2 | Antes | 5,9 | 2447 | 6,93 | 393,8 | 60,66 |
| 2 | Parado | 3,5 | 2047 | 0 | 0 | 60,66 |
| 2 | Retomado | 8,2 | 2451 | 5,91 | 370,8 | 60,68 |

CPU WSL em janela de um segundo e uso de containers via `docker stats`.
São amostras operacionais, sem carga controlada. Os zeros da PoC
representam o container efetivamente parado.

## MiniStack e isolamento

O MiniStack foi conectado temporariamente à rede Docker
`k3d-pulumi-lab-poc`. No namespace `persistence-poc`, um Service sem seletor
e um EndpointSlice apontaram para o IP do container nessa rede, porta 4566.
O pod resolveu `ministack-poc.persistence-poc.svc.cluster.local` via
CoreDNS (`10.43.0.10`), recebeu resposta HTTP 2xx e
`DescribeVpcsResponse` na API EC2 simulada. Do host, a consulta Boto3
retornou duas VPCs e EKS `ACTIVE`. A rede da PoC continha somente seu
servidor e o MiniStack durante a integração. Nenhuma porta extra foi
publicada. As portas do host permaneceram em loopback (PoC 16544,
MiniStack 4567, Kind com suas portas preexistentes). O Service, o
EndpointSlice e o anexo temporário foram removidos após o teste.
PoC e MiniStack foram parados ao final, com volumes e kubeconfig preservados.

## Diagnóstico de GitHub Actions

A API pública retornou zero execuções e nenhum PR da branch
`feature/devsecops-hardening` com destino a `main`. A branch `main`
tinha três execuções por push, todas bem-sucedidas. O workflow dispara
push somente em `main`, PR com destino a `main` e despacho manual.
Portanto, o push existente na feature branch não satisfaz o filtro.
As validações Python/Bash, Helm e Trivy continuam no workflow, cuja
validação remota na feature branch fica pendente. [Eventos do Actions](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows) · [API de execuções](https://api.github.com/repos/alexjcjunior/pulumi-lab/actions/runs?branch=feature%2Fdevsecops-hardening).

## Estratégia e aceite da Fase 1B

1. Após aprovação, versionar a configuração do cluster final `pulumi-lab`
   com kubeconfig, rede, porta e volumes exclusivos. Planejar a transição
   do K3d operacional preexistente sem excluir os volumes atuais.
2. Manter EKS e Node Group simulados, rede, rotas, NAT, IAM e outputs
   existentes em `components/eks.py`, `components/node_group.py` e
   `__main__.py`. Nesta proposta, o código Pulumi não precisa mudar.
   Se for necessário isolar os diagnósticos Python, separar os campos
   AWS simulada e Kubernetes local em `scripts/health.py`, reaproveitando
   inventário e validação de endpoints. Qualquer mudança ao ciclo de vida
   dos recursos registrados exige plano e autorização próprios.
3. Padronizar as verificações Bash de identidade, endpoint e volume, o
   start/stop, a restauração de réplicas e os estados operacional e
   intencional. Definir como atualizar o destino privado quando o IP do
   MiniStack mudar. Validar o DNS interno e evitar fallback para AWS real.
4. Aceitar a fase quando a imagem endurecida e os gates HIGH/CRITICAL
   forem preservados, o Helm entregar 2/2 réplicas, as probes e o HTTP
   passarem, e dois ciclos demonstrarem recuperação com dados, kubeconfig e
   stack preservados. Registrar CPU, RAM e conflitos de portas.
5. Introduzir perfis progressivamente após validar o core. `app`, `data`,
   `gitops`, `monitoring` e `full` permanecem planejados. GHCR e ArgoCD
   seguem condicionados às aprovações e validações de suas fases.
