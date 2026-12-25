# Requisitos e contratos

## Funcionais

Aceitar relatórios sintéticos CSV/JSON; gravar report PENDING e outbox atomicamente; consultar lista paginada e estado por ID; download de COMPLETED; tolerar falha do relay/worker e duplicatas, ACK após commit seguro; métricas/logs/traces e SRE Agent posterior; perfis locais com intenção e persistência.

## API proposta

| Método e rota | Sucesso | Erros |
| --- | --- | --- |
| GET /health/live | 200 processo apto | 500 falha interna |
| GET /health/ready | 200 DB e admissão outbox aptos | 503 |
| GET /metrics | 200 Prometheus interno | 403 externo |
| POST /api/v1/reports | 202, ID e Location; mesma chave/payload retorna mesmo ID | 400, 409 conflito, 413 tamanho, 429 limite, 503 |
| GET /api/v1/reports | 200 lista cursor, limite 20/100 | 400, 503 |
| GET /api/v1/reports/{id} | 200 estado | 404, 503 |
| GET /api/v1/reports/{id}/download | 200 stream CSV/JSON | 404, 409 antes de COMPLETED, 503 |

OpenAPI nas Fases 2/3, exemplos sintéticos, request ID, Idempotency-Key obrigatória para POST, erros JSON e validação. Corpo ≤64 KiB, output ≤1 MiB; hipóteses HTTP metadados 5s, download streaming 15s, DB 2s, SDK AWS 5s/chamada com retry orçado. NGINX limita corpo/upstream. MVP local com cliente sintético fixo e acesso loopback; autenticação/autorização real antes de exposição externa.

## Objetivos iniciais (hipóteses)

| Área | Meta a validar |
| --- | --- |
| Disponibilidade | 99% de requisições elegíveis nas janelas programadas de 30 dias, desligamentos planejados explícitos. |
| Latência | p95 GET ≤200 ms; POST ≤500 ms em carga normal. |
| Processamento | 95% jobs aceitos COMPLETED ≤120s normal; pico controlado ≤15 min. |
| Integridade | Uma solicitação lógica por chave, sem regressão terminal, ACK após commit. |
| Backpressure | Concorrência limitada, 429/503 sob saturação, backlog observável. |
| Segurança | Credenciais fictícias, endpoints locais explícitos, Secrets fora do Git, RBAC mínimo, imagens endurecidas, HIGH/CRITICAL bloqueantes. |
| Operabilidade | Probes distintas, graceful shutdown, logs estruturados, runbooks. |
| Recuperação | RTO 15 min para restart recuperável, RPO zero para commits duráveis em parada normal; perda de disco RPO ≤24h apenas após backups testados em fase autorizada. |

SLI disponibilidade = requisições válidas sem erro de serviço / elegíveis, excluir 4xx por entrada inválida, contar 429 por saturação conforme objetivo acordado. Janelas de parada registradas previamente. SLO 99% → error budget 1%, 10.000 requisições → 100 falhas. SLA é compromisso hipotético de produção. MTTD/MTTR medidos da falha até detecção/recuperação.

Liveness indica processo e não depende de DB/SQS. Readiness exige DB e admissão outbox; SQS off pode ser tolerado temporariamente até limite de backlog/idade. Redis indisponível não torna readiness negativa por si. Worker sinaliza capacidade de consumir. SIGTERM interrompe admissão/long polling e drena trabalho em grace period inicial 30s; trabalho incompleto volta via visibility.

Fase 1 prova persistência e CI; Fase 2 API mínima stdlib; Fase 3 dados/mensageria/worker. Redis e ferramentas adicionais evoluem por necessidade comprovada.
