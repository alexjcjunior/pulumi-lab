# Capacity planning

## Baseline e método

Host 32 GB físicos conforme informado; WSL reportou 15971 MiB total, 8 CPUs virtuais, 14348 MiB disponíveis e 940 GiB de disco livre. Orçamento deve preservar capacidade para Windows e outros estudos. [Diagnóstico](diagnostico.md)

Antes/depois de cada fase registrar CPU WSL por amostra de /proc/stat, free -m, df -h, docker stats apenas de contêineres identificados do projeto, docker system df como total compartilhado, consumo de pods/PVC quando disponível. Repetir três amostras em idle/carga limitada; comparar picos e médias. Nenhuma limpeza global.

## Demanda sintética e limites

- Sessão normal 30 min/dia, 0,2 criação/s (360 jobs/dia), até 5 GET/s. Teto inicial 1000 jobs/dia.
- Pico exploratório 10 criações/s por 60s, limitado pela admissão; 429 pode ser resultado correto.
- Worker inicial 2 goroutines, serviço hipotético 0,5–2s/job. Capacidade conservadora = 2/2s = 1 job/s. A 0,2/s, utilização ≈20%. Pico aceitando 600 eventos processaria 60 durante pico, backlog ≈540, drenagem a 0,8/s ≈675s (11min15). SLO pico 15min é hipótese.
- Output médio 100 KiB, máximo 1 MiB, retenção 7 dias: 360 × 7 × 100 KiB ≈246 MiB; teto 1000 × 7 × 1 MiB ≈6,84 GiB. Reservar 10 GiB para objetos/órfãos, com política testada de retenção. Metadados/outbox 7 dias, orçamento SQL adicional 2 GiB.
- Pool PostgreSQL 5 conexões por processo, máximo global app 20; API e worker/relay compartilhado ~10. Recalcular para HPA.
- Outbox limite preliminar 1000 eventos ou idade >5min → bloquear admissão; acompanhar queue depth e oldest message. Cache TTL 30s para consultas, invalidar após commit, medir hit/miss.

## Perfis operacionais propostos

Tetos de planejamento, não medições. Valores adicionais por módulo em execução; dependências somam seus próprios tetos.

| Perfil | Dependências | CPU pico (vCPU) | RAM (GiB) | Disco (GiB) |
| --- | --- | ---: | ---: | ---: |
| core | Docker, MiniStack, K3d 1 server | 2 | 2,0 | 5 |
| data | core; PostgreSQL, Redis opcional | 1 | 1,5 | 12 |
| app | core, data para Reports; NGINX sozinho só core | 1,5 | 0,6 | 2 |
| gitops | core; ArgoCD | 0,75 | 1,2 | 2 |
| monitoring | core e alvos elegíveis; gitops opcional | 1,5 | 3,0 | 10 |
| full | soma | 6,75 | 8,3 | 31 |

Manter ≥4 GiB WSL disponíveis antes de habilitar módulos novos, teto lab ≤9 GiB e CPU concorrente ≤7 vCPU; reduzir retenção ou desligar perfis por dependência se exceder. Disco mínimo livre 20 GiB, reserva extra ≥5 GiB para builds; full exige ≥36 GiB livre antes da criação. Não limpar cache/volumes de outros projetos. Reservas de pods distribuídas e recalculadas com dados reais. Desabilitar addons não usados; metrics-server somente quando HPA for exercitado.

### Observabilidade

Hipóteses: Prometheus 24–48h, scrape 30s, Loki/Tempo 24h, amostragem de traces 10%, dashboards mínimos, Alertmanager uma instância. Limitar ingestão e retenção; se necessário ativar componentes individualmente.

### Gestão futura

Fase 1 propõe extensão dos scripts atuais com start-lab.sh --profile <perfil> e stop-lab.sh --profile <perfil> após prova do cluster candidato. Resolver grafo de dependências, validar labels/contexto, lock e estado por módulo, preservar escala e dados. Parar em ordem inversa (monitoring/gitops conforme necessário, app, data, core), recusar core com dependentes ativos sem autorização de stop coordenado. GitOps deve respeitar intenção de parada e pausar autosync do módulo durante parada manual aprovada, retomando reconciliação depois. Scripts atuais e bloqueio INC-002 permanecem nesta fase.

Fontes: [K3s requirements](https://docs.k3s.io/installation/requirements), [K3s resource profiling](https://docs.k3s.io/reference/resource-profiling).

### Medição da PoC K3d

As amostras de CPU e RAM da [Fase 1A](../fase-1a-k3d.md) cobrem um servidor K3s,
NGINX de teste e MiniStack. O K3d operacional estava desligado durante o
experimento. Use as medições para dimensionar o perfil core inicial.
Os demais perfis e o consumo sob carga permanecem estimativas.

### Medição da Fase 1B

O [relatório do K3d definitivo](../fase-1b-migracao-k3d.md) registra amostras
de CPU e RAM dos perfis `core` e `full` e de duas paradas completas.
O nó único e os addons desabilitados limitam consumo. O orçamento dos
perfis `data`, `gitops` e `monitoring` permanece estimado.

### Fase 1D — orçamento do ArgoCD no lab

O bootstrap não HA reserva 275 milicores e 512 MiB para os quatro processos
permanentes. Os limites somam 1,05 vCPU e 1152 MiB. O job de inicialização
do Redis tem orçamento transitório de 25 milicores e 32 MiB em requests.
ApplicationSet fica com zero réplicas, e Dex e notifications ficam
desabilitados. A RAM planejada permanece dentro dos 1,2 GiB do perfil;
os limites de CPU permitem rajadas acima dos 0,75 vCPU estimados.

O gate de imagens impediu a instalação. O [relatório](../fase-1d-argocd-gitops.md)
registra o consumo real de core e NGINX local. As medidas com ArgoCD e
com NGINX sincronizado por GitOps ficam pendentes.
