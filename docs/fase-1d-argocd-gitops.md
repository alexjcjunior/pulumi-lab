# Fase 1D — ArgoCD e GitOps

## Estado em 25/12/2026

O bootstrap e os manifests estão preparados. **A instalação ficou bloqueada
pelo gate HIGH/CRITICAL.** O teste do bootstrap recusou as imagens antes de
criar o namespace `argocd`. Nenhum componente do ArgoCD foi instalado e a
transferência de autoridade permanece pendente. O Helm CLI continuou
responsável por `lab-web` no K3d `pulumi-lab`.

A `main` local e remota estavam no SHA
`950da26a56473f8070dc780c0c7361e95d211b80`. Seis alterações locais de
documentação da Fase 1C foram preservadas. Docker 29.10.1, K3d 5.9.0,
K3s 1.35.5+k3s1, kubectl 1.34.0 e Helm 3.19.0 foram conferidos. O DNS do
WSL resolveu GitHub e GHCR. GitHub retornou 200 e a raiz da API autenticada
do GHCR retornou o desafio 401 esperado. A imagem NGINX pública por digest
foi consultada e analisada pelo Trivy.

## Instalação preparada

ArgoCD **v3.6.7** e Helm Chart **10.20.14**, ambos fixados. A distribuição
3.6 inclui Kubernetes 1.35 na matriz testada. O bootstrap é não HA,
com servidor web, repo-server, application-controller e Redis de uma
réplica. Dex e notifications estão desabilitados. O chart declara
ApplicationSet com zero réplicas. O servidor renderizado é ClusterIP,
TLS habilitado e autenticação local habilitada. O endpoint
`https://127.0.0.1:8089` só estará disponível após instalação aprovada e
port-forward de `svc/argocd-server` de 8089 para 443 restrito a localhost.
O [runbook de diagnóstico](runbooks/argocd-troubleshooting.md) mostra
os comandos de acesso, logs e a consulta da senha diretamente no terminal.
[Release v3.6.7](https://github.com/argoproj/argo-cd/releases/tag/v3.6.7) ·
[Matriz de Kubernetes](https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/docs/operator-manual/tested-kubernetes-versions.md).

## Arquitetura e autoridade

- `gitops/bootstrap/values.yaml` define instalação, limites e RBAC de
  destino. A configuração in-cluster usa a identidade Kubernetes do
  controller, sem token embutido nos valores. Não são renderizados
  ClusterRole, ClusterRoleBinding nem Ingress. As permissões de escrita
  no destino permitem apenas patch/update do Deployment e Service
  existentes chamados `lab-web-nginx`. Recriar deliberadamente esses
  recursos exige devolver a autoridade ao modo local.
- `gitops/projects/pulumi-lab.yaml` restringe o AppProject ao repositório
  `https://github.com/alexjcjunior/pulumi-lab.git`, ao destino
  `https://kubernetes.default.svc`, ao namespace `helm-lab` e aos tipos
  Deployment e Service. A Application `lab-web` renderiza
  `helm/nginx` na `main`, com `releaseName: lab-web`, nomes e
  selectors preservados e tracking por anotação. O manifesto inicial
  usa sync manual, sem prune automático e sem self-heal.
- `gitops/environments/lab/nginx-values.yaml` declara duas réplicas
  e `ghcr.io/alexjcjunior/pulumi-lab-nginx@sha256:8b490ac67927d3392a549d3214c2509123c4b9f12148a89995e4ae6823249f1f`.
  A tag de origem é `sha-950da26a56473f8070dc780c0c7361e95d211b80`.
  Os demais controles de UID/GID, probes e segurança vêm do chart
  existente.
- Helm CLI mantém histórico e Secrets da release, usados no modo local.
  ArgoCD usa Helm como renderer e aplica os recursos na API do Kubernetes.
  A transferência não executa `helm uninstall`. O script só ativa
  GitOps quando os manifests coincidirem com a `main` pública e o
  bootstrap estiver pronto. Desanexar a Application usa exclusão sem
  cascata, depois de pausar e verificar que não há operação ou finalizer.

### Perfis

| Perfil | Dependências e ação |
| --- | --- |
| `core` | MiniStack e K3d. Não muda a autoridade da aplicação. |
| `app` | Core mais NGINX, pelo responsável atual. |
| `gitops` | Core mais bootstrap do ArgoCD. A Application é ativada separadamente. |
| `full` | Core, aplicação e componentes já provisionados. Preserva o modo local offline. |

No modo local, o start restaura as réplicas registradas e o Helm CLI usa a
imagem importada. Em GitOps, o start consulta sync e health e
`deploy.sh` recusa alteração via Helm. O stop completo preserva a escala
declarada e para apenas os serviços do laboratório. A parada parcial é
reservada ao modo local. `app-mode.sh pause` bloqueia novas reconciliações
e `resume` restaura o processamento sem mudar a política de sync.

## Segurança e validações

| Alvo ou teste | Resultado |
| --- | --- |
| ArgoCD v3.6.7 | Trivy: 34 HIGH e 1 CRITICAL |
| ArgoCD v3.5.13, alternativa estável | Trivy: 57 HIGH e 1 CRITICAL |
| Redis 8.6.4-alpine do chart | Trivy: 24 HIGH |
| Configuração do bootstrap com RBAC padrão | Trivy: três CRITICAL por permissões amplas |
| Bootstrap com RBAC por namespace | Permissões amplas removidas. Trivy ainda sinaliza KSV-0056 HIGH na escrita restrita ao Service existente |
| NGINX por digest e manifesto do ambiente | Trivy Image e Config HIGH/CRITICAL aprovados |
| Render e schemas | Helm Lint/Template aprovados. Application e AppProject validados contra os schemas das CRDs oficiais |
| Validações locais | Pytest 17 aprovados (três avisos), Ruff Check/Format, ShellCheck, sintaxe Bash, Actionlint e diff sem erros |
| Regressão do modo local | Core, app, pausa parcial, recuperação 2/2 com HTTP 200 e stop completo passaram |
| Preflight real | Rejeitou as imagens antes da instalação. Nenhum namespace ArgoCD. O comando de transferência também recusou a `main` sem manifests |
| Manifesto do NGINX no cluster | Deployment e Service aceitos em dry-run no servidor. Nenhuma sincronização GitOps foi simulada |

As duas imagens ArgoCD relataram o mesmo CRITICAL CVE-2026-37236. Nenhuma
exceção foi criada. Para destravar o bootstrap é preciso avaliar imagens
corrigidas e resolver formalmente a política de escrita necessária no
Service. A CI existente continua fazendo testes e publicação, sem deploy.
A implementação da Fase 1D foi autorizada para publicação em branch de
feature, sem merge. A Application segue a `main` e ainda não foi criada.

## Consumo medido

| Momento | CPU WSL | RAM WSL usada | Disco WSL |
| --- | ---: | ---: | ---: |
| Diagnóstico, laboratório desligado | — | 2027 MiB | ~19 GiB |
| Core ativo, sem ArgoCD | 16,5% | 2463 MiB | 19.997.536.256 bytes |
| Modo local, NGINX 2/2 | 4,2% | 2529 MiB | — |
| Desligamento final | 2,1% | 2039 MiB | 20.007.108.608 bytes |

No primeiro core ativo, o container K3d usava 347,7 MiB e o MiniStack
60,66 MiB. A estimativa core da Fase 0 era 2 GiB de RAM. Para GitOps, os
requests calculados são 275 milicores e 512 MiB permanentes, ante o
orçamento estimado de 0,75 vCPU, 1,2 GiB de RAM e 2 GiB de disco.
Não houve medição com ArgoCD instalado ou com NGINX em GitOps. A stack
Pulumi permaneceu com 33 recursos e hash idêntico. O Kind do
`devops-lab` manteve ID e horário de início. O laboratório foi deixado
em `STOPPED`, com duas réplicas registradas para a próxima retomada.

## Perguntas de entrevista

**O que é GitOps?** O Git contém o estado desejado versionado; um
controlador compara com o estado real e reconcilia as diferenças.

**Synced e Healthy são equivalentes?** Sync compara os manifests com
o estado real. Health indica se os recursos estão operacionais.
Uma aplicação pode estar Synced enquanto os pods aguardam o rollout.

**O que são drift, self-heal e prune?** Drift é divergência entre
Git e cluster. Self-heal reaplica o estado Git sobre alterações fora
do Git. Prune remove recursos gerenciados que saíram do estado desejado.

**Para que servem AppProject e Application?** O projeto limita origem,
destino e tipos de recurso. A aplicação descreve o que renderizar,
onde reconciliar e com qual política. RBAC do Kubernetes continua
delimitando o que o controller consegue alterar.

**CI, CD e rollback são a mesma coisa?** CI testa e publica a imagem
verificada. CD reconcilia o digest declarado. No modo GitOps, rollback
reverte a revisão no Git; Helm Rollback só é usado enquanto o Helm é a
autoridade local. [Runbook de rollback](runbooks/gitops-rollback.md).

## Critérios para iniciar a Fase 2

1. Aprovar as imagens e a configuração no gate, instalar e validar os
   componentes e a interface TLS autenticada.
2. Revisar e autorizar a incorporação dos manifests na `main`.
3. Com a origem Git real, testar sync manual sem prune, 2/2, digest,
   probes e HTTP. Demonstrar drift 2→3, depois self-heal 3→2 com tempo
   registrado.
4. Publicar uma mudança autorizada no Git, observar 3/3, reverter
   pelo Git e conferir 2/2 e HTTP 200. Completar dois ciclos de
   desligamento preservando AppProject, Application, PVCs e dados.
5. Registrar o consumo medido pós-instalação e pós-sync e obter
   autorização para iniciar Go. A Fase 2 ainda não começou.

Commit proposto: `feat: prepare ArgoCD GitOps with scoped ownership and security gates`.
