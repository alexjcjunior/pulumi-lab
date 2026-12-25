# Roadmap

## Base já entregue

- [x] Modelar rede, IAM e EKS no MiniStack com Pulumi.
- [x] Empacotar NGINX com Helm e migrar Pulumi TypeScript para Python, automação Bash e diagnóstico Boto3.
- [x] Validar preview dev e retirar legado TypeScript.
- [x] Hardening NGINX e probes, CI Python/Bash/Helm e gate Trivy validado localmente.
- [x] Implementar e testar gestão parcial local, bloqueio do stop completo no INC-002 (alterações locais preservadas).
- [ ] Validar CI remota e tratar MEDIUM/LOW restantes.

## Fase 0 — Planejamento (23/12/2026)

- [x] Diagnóstico Git, stack, ferramentas, baseline e CI pública.
- [x] System Design, capacidade, cenários e ADRs propostos.
- [x] Investigação de alternativas de persistência e recomendação K3d.
- [x] Aprovação do desenho e autorização das fases 1A e 1B.

[System Design](docs/system-design/README.md) · [ADRs](docs/adr/README.md) · [Diagnóstico](docs/system-design/diagnostico.md)

## Fase 1 — Plataforma base

- [ ] Revisar alterações locais scripts, preservar histórico hardening, confirmar DNS e executar CI remota no SHA exato. Tratar falhas sem ignore.
- [x] Adotar K3d autorizado para start/stop, com kubeconfig exclusivo, volume Docker nomeado e medição de recursos. A validação operacional está em [gerenciamento do laboratório](docs/gerenciamento-laboratorio.md).
- [x] Separar o ciclo de MiniStack/Kubernetes e validar rede privada e identidade na Fase 1B.
- [x] Implementar perfis core/app/full com lock, estado e dependências.
- [ ] Implementar perfis data/gitops/monitoring após a chegada dos serviços.
- [ ] Configurar GHCR após gates e autorização, tags commit/digest e permissões mínimas.
- [ ] Instalar ArgoCD incrementalmente (após prova de persistência), sincronizar chart NGINX por Git e testar rollback.

**Aceitação:** CI remota comprovada, prova de persistência aprovada, orçamento respeitado, imagem/digest verificados e reconciliação GitOps demonstrada. Nenhuma migração do cluster/alteração Pulumi legado sem autorização específica.

## Fase 2 — Fundamentos Golang

- [ ] Confirmar Go estável suportado, Go Modules, API HTTP mínima net/http, config env, slog, request ID, timeouts, shutdown, probes e metrics.
- [ ] Exercícios structs/interfaces/context/goroutines/channels e testes httptest.
- [ ] Dockerfile multi-stage non-root e CI gofmt/vet/test/race/govulncheck + Trivy.
- [ ] Esqueleto OpenAPI e chart inicial; validar HTTP local.

**Aceitação:** testes reproduzíveis, gate passa, API liveness/readiness e shutdown demonstrados.

## Fase 3 — Reports Platform

- [ ] PostgreSQL com PVC, migrations, índices, pool, constraints, concorrência; API REST e Idempotency-Key.
- [ ] Validar suporte MiniStack S3/SQS/DLQ/IAM; Pulumi módulos adicionais com preview aprovado e endpoints locais.
- [ ] Transactional outbox relay, worker concorrente, long polling, visibility, retry/jitter, DLQ e graceful shutdown.
- [ ] Relatório CSV/JSON em S3, ponteiro durável e download, integração NGINX.
- [ ] Charts/CI/GHCR/digests e GitOps por PR; NetworkPolicy, RBAC e recursos conforme necessidade.
- [ ] Redis somente após medição: TTL, cache hit/miss, invalidação e fallback DB.

**Aceitação:** POST 202, download válido, duplicatas/crash/concorrência e DLQ testados, zero HIGH/CRITICAL no gate.

## Fase 4 — Observabilidade

- [ ] Prometheus/Grafana RED/USE, queue, worker, DB e Kubernetes; medir recursos.
- [ ] Loki logs estruturados, OTel Collector e Tempo traces com contexto assíncrono.
- [ ] Alertmanager alertas acionáveis, retenção e labels limitados.

**Aceitação:** dashboards e alertas testados, trace API→worker correlacionado, perfil monitoring dentro orçamento.

## Fase 5 — SRE Agent

- [ ] Módulo Go independente: probes HTTP/worker dependências concorrentes com timeouts, client-go read-only, métricas e logs.
- [ ] Tests/RBAC mínimo, Dockerfile e Helm, nenhuma correção destrutiva automática.

**Aceitação:** testes de timeout e permissão, métricas coletadas, consumo registrado.

## Fase 6 — Escalabilidade e confiabilidade

- [ ] k6 normal/picos/rampa/saturação/soak limitado; HPA com metrics API.
- [ ] SLI/SLO/SLA hipotéticos, error budget, MTTD/MTTR; runbooks e incident management.
- [ ] Chaos controlado: pod/worker, duplicatas, serviços indisponíveis, backlog e rollback.
- [ ] DR com autorização, prova RTO/RPO e dados sintéticos.

**Aceitação:** exercícios documentados com hipótese, medidas reais, recuperação e melhorias; sem interferência em outros labs.

## Fase 7 — Portfólio

- [ ] README, diagramas, ADRs e runbooks finais, evidências e limitações.
- [ ] Material LinkedIn/entrevista, apresentação das decisões e exercícios.

**Aceitação:** evidências rastreáveis, linguagem precisa sobre simulador e ausência de HA real, projeto reproduzível.

### Regra transversal

Medir CPU/RAM/disco antes/depois de cada fase conforme capacity planning, preservar funcionalidades e dados, validar gates e escopo. Nenhuma fase seguinte inicia sem aprovação do usuário. Sem AWS real, serviços pagos, push/merge ou destruição sem autorização.

### Fase 1A e condição para a Fase 1B

A [Fase 1A](docs/fase-1a-k3d.md) registra a prova de persistência, conectividade e
diagnóstico da CI. A definição do cluster definitivo `pulumi-lab`, a
padronização da operação, os perfis, GHCR e ArgoCD seguem como etapas futuras
com aprovação própria. O K3d operacional aprovado anteriormente
(`pulumi-lab-k3d`) tem ciclo de vida separado da PoC.

### Fase 1B — Cluster definitivo local

O cluster definitivo `pulumi-lab` e os perfis `core`, `app` e `full` substituem a
operação do K3d anterior. Veja os [resultados e limitações](docs/fase-1b-migracao-k3d.md).
`data`, `gitops` e `monitoring` continuam planejados. A Fase 1C (CI remota
e GHCR) depende de aprovação.

### Fase 1C — GitHub Actions e GHCR

- [x] Gatilhos, permissões mínimas, validações bloqueantes e preparação local do fluxo GHCR.
- [x] Helm com suporte à imagem importada local e a referência de registry por digest.
- [ ] Publicar commits da feature e validar a CI remota com autorização.
- [ ] Publicar a primeira imagem verificada no GHCR com autorização, registrar o digest e validar o pull no K3d.
- [ ] Aprovar Fase 1D após os critérios no [relatório da Fase 1C](docs/fase-1c-ci-ghcr.md).

### Fase 1D — ArgoCD e GitOps

- [x] Versionar bootstrap não HA, AppProject, Application e valores do lab.
- [x] Implementar seleção de autoridade, proteção do deploy local e pausa da reconciliação.
- [x] Validar render Helm, schemas e regressão do modo local.
- [ ] Instalar uma versão de ArgoCD e Redis aprovada no gate.
- [ ] Aprovar a configuração na `main` e validar sync, drift, self-heal, rollback Git e dois ciclos de persistência.
- [ ] Aprovar início da Fase 2 após os critérios do [relatório](docs/fase-1d-argocd-gitops.md).
