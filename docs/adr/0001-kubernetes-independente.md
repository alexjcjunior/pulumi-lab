# ADR-001 — Kubernetes independente do MiniStack

**Estado:** K3d definitivo adotado na Fase 1B, após a prova da Fase 1A e autorização. GHCR e GitOps permanecem no roadmap.

## Contexto

Imagem MiniStack instalada digest e4df975ccaca... persiste metadados AWS mas remove o Kubernetes e volumes anônimos no shutdown; EKS restaurado fica sem K3s. Observado no INC-002. Nesta coleta MiniStack parado e container K3s ausente. PostgreSQL e observabilidade terão estado em PVC, logo o lifecycle Kubernetes precisa ser independente.

## Alternativas

| Opção | RAM idle estimada | Persistência/start-stop | ArgoCD/observabilidade | Complexidade |
| --- | ---: | --- | --- | --- |
| K3s independente nativo WSL | 0,7–1,5 GiB | systemd stop/start; data-dir persistente e token protegido | APIs Kubernetes padrão; validar | Instalação no sistema, serviços e rede WSL |
| Kind dedicado | 1–2 GiB | containers Docker; stop/start manual dos nodes requer prova; delete remove cluster, PVCs precisam configuração | APIs padrão; validar | Familiar ao usuário, kubeadm, isolamento do Kind existente |
| K3d dedicado | 0,8–1,6 GiB | cluster stop/start oficiais; mounts/volumes explícitos para dados/PVCs | K3s em Docker; validar Helm/Argo/exporters | Configuração declarativa, rede e import de imagens |
| K3s gerenciado MiniStack | histórico 598–661 MiB com workloads variáveis | reaper remove container/volumes; estado EKS apenas metadados | Funcionou anteriormente, perda do cluster quebra GitOps/dados | Menor instalação, acoplado ao INC-002 |

Faixas são hipóteses, não benchmarks. Core reserva 2 GiB para Kubernetes e MiniStack. Referências: [K3s arquitetura](https://docs.k3s.io/architecture), [K3s backup/restore](https://docs.k3s.io/datastore/backup-restore), [Kind](https://kind.sigs.k8s.io/docs/user/quick-start), [K3d configuração](https://k3d.io/stable/usage/configfile/), [K3d stop](https://k3d.io/stable/usage/commands/k3d_cluster_stop/), [K3d start](https://k3d.io/stable/usage/commands/k3d_cluster_start/).

## Decisão inicial e histórico

O K3d operacional inicial `pulumi-lab-k3d` usou um servidor K3s, kubeconfig exclusivo e API em `127.0.0.1:16543`. Config versionada com volume/bind explícito para data-dir e PVs; proteger token/certificados fora do Git. Sem agentes adicionais inicialmente e addons não usados desabilitados. Rede privada precisa conectar pods ao MiniStack, que mantém porta host restrita. Cluster fora do reaper MiniStack.

Preservar stack dev, recursos Pulumi, volumes e arquivos existentes. Validar candidato isolado primeiro; registro EKS simulado legado não representa o runtime candidato. Alteração futura de EKS/stack necessita plano Pulumi e autorização separada. Contexto do devops-lab fora do escopo.

## Prova de aceitação da Fase 1

1. Validar versão suportada, orçamento core e baseline CPU/RAM/disco.
2. Criar candidato isolado **após autorização**, aplicar namespace/PVC e pod marcador com string sintética.
3. Validado em dois ciclos de stop/start com PVC e arquivo marcador. O namespace, o volume e os dados sobreviveram, o node retornou Ready e o NGINX respondeu HTTP 200. O pod avulso foi recriado para remontar o PVC.
4. Provar independência do MiniStack e conectividade privada usando ciclo em instância isolada autorizada; evitar remover volumes existentes.
5. Provar import de imagem e reconciliação Helm/GitOps; medir RTO e persistência, backup/restore somente em exercício autorizado.
6. Se falhar, manter candidato isolado, revisar ADR (K3s nativo como alternativa). Migração do cluster atual somente após autorização específica.

## Consequências

Separar ciclos facilita liberar memória preservando dados entre paradas normais se a prova passar. Adiciona configuração de rede/PVC/kubeconfig. Persistência não protege contra perda de disco ou delete; DR exige backups autorizados e testados. Um host/um node sem HA.

## Validação separada da Fase 1A

A PoC `pulumi-lab-poc` usa um data-dir nomeado e kubeconfig exclusivo.
A [Fase 1A](../fase-1a-k3d.md) registra as medições e a decisão de preservar
EKS/Node Group como metadados simulados enquanto a stack existente estiver
em uso. A definição e adoção do cluster definitivo `pulumi-lab` dependem de
aprovação da Fase 1B.

## Adoção definitiva na Fase 1B

O cluster `pulumi-lab` substitui o alvo operacional dos scripts e preserva
`pulumi-lab-poc` e `pulumi-lab-k3d` desligados com seus volumes. A API fica
em `127.0.0.1:16545`. MiniStack e K3d compartilham somente a bridge deste
projeto. Um Service com EndpointSlice reconciliado resolve o destino privado
sem fixar endereços Docker na configuração. As decisões de escopo, o contorno
do INC-002 e as evidências estão no [relatório da Fase 1B](../fase-1b-migracao-k3d.md).
