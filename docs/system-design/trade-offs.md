# Trade-offs e conceitos

| Conceito | Aplicação | Custo/alternativa |
| --- | --- | --- |
| Escala horizontal e vertical | Aumentar recursos do pod ou réplicas API/worker | Mais conexões DB, limite do host; medir antes de HPA |
| Alta disponibilidade / SPOF | Réplicas tratam falha de processo; host, node, DB e MiniStack são SPOFs | Produção exige múltiplos nodes/AZ e teste de failover |
| Load balancing | Service distribui para pods ready, NGINX proxy | Ingress opcional; ClusterIP + port-forward inicialmente |
| Fault tolerance | Outbox, retry limitado, leases, DLQ, shutdown | Estado complexo e reconciliação |
| Eventual consistency | Banco confirma aceitação, fila/objeto convergem depois | Cliente consulta estado, janela de atraso |
| Idempotência | Constraint client/key, hash payload, token/CAS final | Armazenar chaves e tratar conflitos |
| Retry exponencial e jitter | Transientes com backoff aleatório e deadline | Amplificação de carga; limite de tentativas |
| Timeout | Context HTTP/SQL/SDK; visibility acima do processamento | Curto demais gera falsos erros; longo prende recursos |
| Circuit breaker | Avaliar após falhas repetidas por dependência, open/half-open | Rejeita durante recuperação; timeouts primeiro |
| Rate limiting | POST admissão, quota e body limit; 429 | Menos aceitação sob pico; definir por demanda |
| Backpressure | Concurrency=2, outbox cap, backlog age, 503 | Protege DB e RAM, demora na fila |
| Cache | Redis cache-aside só após evidência de leituras repetidas | Custo de memória/dependência; fallback DB |
| Cache invalidation | TTL 30s, invalidar após commit, versões para corrida | Janela de leitura antiga; nunca para claims |
| DLQ | Isolar esgotamento e inválidas, redrive limitado | Retenção/operação; provar suporte MiniStack |
| RTO/RPO | Objetivos de retorno e perda; exercícios DR | Persistência exige prova e backups autorizados |
| Consistência/disponibilidade | DB protege invariantes, 503 sem DB; outbox aceita temporariamente sem fila | Disponibilidade reduzida sob partição |
| Transactional outbox | Report+evento transacional, relay lógico separado | Polling/leases/duplicatas; CDC acrescenta complexidade |
| Menor privilégio | Identidades por workload, token off, RBAC read-only, endpoints locais | Testar enforcement; IAM simulado não prova AWS real |

## Escolhas educativas

Go para API/worker/agent, stdlib net/http/slog/context primeiro; driver PostgreSQL, SDK AWS v2 e telemetria quando necessários. PostgreSQL fornece transações e constraints para concorrência; SQLite simplificaria mas reduziria prática de DB distribuído. Redis posterior, índices e cache HTTP podem bastar. SQS standard desacopla e suporta retry, FIFO não elimina idempotência. S3 evita arquivos grandes no SQL. Python/Boto3/Pulumi preservam a infraestrutura; Docker/Helm/NGINX reutilizam hardening.

GHCR guarda imagem e digest, Actions valida/constrói, ArgoCD reconcilia uma única autoridade. Prometheus coleta séries, Grafana visualiza, Loki agrega logs, OTel/Tempo rastreiam, Alertmanager alerta; cada ferramenta entra por necessidade e orçamento. SRE Agent pratica probes concorrentes e client-go com RBAC mínimo. k6 mede carga; HPA depende de metrics API/requests, PDB em node único não garante HA.

## Perguntas de entrevista

- Qual janela de falha existe entre escrita SQL e SendMessage? Como outbox reduz perda e ainda admite duplicatas?
- Diferença entre liveness, readiness e startup? Por que API pode aceitar com SQS temporariamente fora?
- Como impedir tentativa vencida de alterar estado final e quando ACK a mensagem?
- Por que duas réplicas num node não resolvem falha do host? Como AWS multi-AZ altera RTO?
- Calcule utilização de worker, backlog e drenagem; como limitar conexão DB?
- Como reagir a Redis indisponível e evitar cache antigo?
- Como separar CI de GitOps e identificar imagem pelo digest?
- Como calcular error budget e evitar labels de alta cardinalidade?
- Qual diferença entre persistência, backup e recuperação? Como INC-002 demonstrou acoplamento do runtime?
