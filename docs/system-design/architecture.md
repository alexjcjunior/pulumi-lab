# Arquitetura proposta

## Visão geral local

```mermaid
flowchart LR
  U[Cliente sintético] -->|HTTP loopback| N[NGINX endurecido]
  subgraph K["Kubernetes independente - um node"]
    N --> A[API Go]
    A --> DB[(PostgreSQL)]
    A -. cache posterior .-> R[(Redis)]
    DB --> O[Relay outbox Go]
    W[Worker Go] --> DB
    SRE[SRE Agent posterior] -. probes read-only .-> A
  end
  subgraph M["MiniStack - ciclo Docker separado"]
    Q[SQS simulada] --> D[DLQ simulada]
    B[(S3 simulado)]
  end
  O --> Q
  Q --> W
  W --> B
  A -->|download autorizado| B
  I[Pulumi Python + Boto3] -->|127.0.0.1:4567| M
```

NGINX existente mantém porta 8080 e Service ClusterIP, acessível por port-forward. API e worker independentes permitem escalar processamento separadamente. PostgreSQL é fonte de verdade; SQS separa recebimento e execução; S3 guarda arquivos; Redis entra com evidência de leituras repetidas. Relay começa como goroutine supervisionada no processo worker; um deployment separado depende de métricas.

MiniStack mantém as APIs AWS simuladas; Pulumi no host usa endpoints loopback explícitos. No cluster independente, o endpoint privado validado é o Service do MiniStack descrito na topologia da Fase 1B. O SDK Go planejado deverá usar esse endpoint de forma explícita, com credenciais fictícias e sem fallback para AWS real. Registro EKS simulado existente permanece legado na stack: o cluster candidato tem infraestrutura Kubernetes própria.

## Comunicação

| Origem → destino | Protocolo / limite |
| --- | --- |
| Cliente → NGINX → API | HTTP JSON/CSV, body limitado, request ID, timeout |
| API/relay/worker → DB | SQL, pool limitado, transações curtas, queries parametrizadas |
| Relay → SQS | SDK Go, evento versionado report_id/event_id e trace |
| Worker → SQS | Long polling, at-least-once, visibility renovável, ACK durável |
| Worker/API → S3 | Bucket privado, upload/download limitado, chave por tentativa |
| API → Redis (posterior) | Cache-aside, TTL, fallback DB |

## Fluxo HTTP

```mermaid
sequenceDiagram
 participant U as Cliente
 participant N as NGINX
 participant A as API
 participant P as PostgreSQL
 U->>N: POST /api/v1/reports + Idempotency-Key
 N->>A: corpo limitado + Request-ID
 A->>A: valida payload
 A->>P: BEGIN + INSERT report PENDING + INSERT outbox
 P-->>A: COMMIT ou conflito de chave
 A-->>U: 202 + Location /api/v1/reports/id
 U->>N: GET /api/v1/reports/id
 N->>A: consulta
 A->>P: SELECT status
 A-->>U: estado observado
```

Constraint unique por cliente sintético/chave e hash do payload canônico. Mesma chave/payload retorna mesmo ID; payload diferente resulta 409. Transação report+outbox elimina aceitação sem intenção de publicação. Relay reclama evento com lease em transação curta, envia SQS fora da transação e marca publicação condicional após sucesso; crash entre envio e marcação gera duplicata esperada. [Padrão Transactional outbox](https://docs.aws.amazon.com/prescriptive-guidance/latest/cloud-design-patterns/transactional-outbox.html)

## Processamento assíncrono

```mermaid
sequenceDiagram
 participant O as Relay
 participant P as PostgreSQL
 participant Q as SQS
 participant W as Worker
 participant S as S3
 O->>P: claim outbox por lease
 O->>Q: SendMessage
 Q-->>O: confirmação
 O->>P: marca publicado e QUEUED se PENDING
 W->>Q: ReceiveMessage long poll
 W->>P: claim condicional + token de tentativa
 alt job terminal
   W->>Q: DeleteMessage
 else processamento autorizado
   W->>W: gera CSV ou JSON sintético
   W->>S: PUT chave imutável por tentativa
   W->>P: CAS token vigente + COMPLETED + ponteiro S3
   P-->>W: commit
   W->>Q: DeleteMessage
 end
```

```mermaid
stateDiagram-v2
 [*] --> PENDING
 PENDING --> QUEUED: relay confirmou envio
 PENDING --> PROCESSING: mensagem chegou antes de confirmação do relay
 QUEUED --> PROCESSING: claim
 PROCESSING --> PROCESSING: lease vencido e nova tentativa
 PROCESSING --> COMPLETED: commit com token vigente
 PROCESSING --> FAILED: falha definitiva
 QUEUED --> FAILED: DLQ reconciliada após tentativas
 COMPLETED --> [*]
 FAILED --> [*]
```

Relay usa CAS PENDING→QUEUED para impedir regressão após consumo antecipado. Worker reclama com transação e token/lease expirável; duplicata durante lease válido posterga visibility e não executa novo trabalho. A tentativa tardia pode gravar objeto separado, mas CAS impede substituir ponteiro final; objetos órfãos serão identificados para expiração sem apagar resultado referenciado. Duplicata terminal recebe ACK. Falha transitória conserva retry por visibility/backoff e lease liberado/expirado. DLQ será reconciliada por rotina dedicada após provar semântica no MiniStack, somente marca FAILED quando não há terminal nem tentativa ativa válida. Mensagem inválida vai para quarentena/DLQ, sem alterar report alheio.

Download consulta DB e transmite objeto COMPLETED. Bucket privado e acesso por cliente lógico; MVP sintético local, autenticação real necessária antes de exposição externa.

## Modelo de dados

| Tabela | Chaves e constraints |
| --- | --- |
| reports | UUID PK, client_id + idempotency_key UNIQUE, request_hash, formato/status CHECK, timestamps, attempt_token/lease_until, s3_key, erro sanitizado; índice (client_id, created_at, id) para cursor. |
| outbox | event_id UUID PK, report_id FK, payload versionado, status, attempts, next_attempt_at, lease/token; índice parcial pendentes por next_attempt_at. |

Migrations no Git com usuário separado da aplicação. Transações curtas, locks/constraints e testes de concorrência com PostgreSQL real local na Fase 3.

## Kubernetes

```mermaid
flowchart TB
 H[WSL2 Docker host] --> C[K3d candidato - 1 server K3s]
 C --> NS[Namespace reports]
 C --> DATA[Namespace reports-data]
 C --> G[Namespace argocd - Fase 1]
 C --> M[Namespace monitoring - Fase 4]
 NS --> N[NGINX Service + Deployment]
 N --> A[API Service + Deployment]
 NS --> W[Worker Deployment]
 DATA --> P[PostgreSQL StatefulSet + PVC]
 DATA -. posterior .-> R[Redis]
 C --> V[(Volume cluster e PVs dedicados)]
```

Nomes/kubeconfig distintos de devops-lab. Probes startup/readiness/liveness, requests/limits, token service account off quando dispensável, UID não root, rootfs read-only, drop ALL, seccomp RuntimeDefault. NetworkPolicy precisa prova no CNI; PDB/HPA são experimentos locais, sem alta disponibilidade em um node.

## CI/CD e GitOps

```mermaid
flowchart LR
 PR[Commit ou PR] --> CI[GitHub Actions]
 CI --> T[Python Bash Go fmt/vet/test/race]
 T --> S[Govulncheck Trivy Helm]
 S --> G{Gate HIGH/CRITICAL}
 G -->|pass| R[GHCR por SHA + digest]
 G -->|fail| F[Corrigir e repetir]
 R --> P[PR de valores por digest]
 P --> Repo[Git estado desejado]
 Repo --> Argo[ArgoCD]
 Argo --> C[Cluster dedicado]
```

Fase 1 valida CI existente e autoriza publicação separadamente; packages:write apenas no job confiável com GITHUB_TOKEN. PRs de forks/branches não confiáveis sem escrita. Fase 2 adiciona Go. CI constrói/testa/escaneia/publica; Argo reconcilia os recursos definidos no Git, revertendo por commit/digest aprovado.

## Observabilidade

```mermaid
flowchart LR
 A[NGINX / API] --> P[Prometheus]
 W[Worker / relay] --> P
 DB[PostgreSQL/Redis exporters] --> P
 K[Kubernetes] --> P
 Agent[SRE Agent] --> P
 A --> L[Loki via coletor leve]
 W --> L
 A --> O[OpenTelemetry Collector]
 W --> O
 O --> T[Tempo]
 P --> G[Grafana]
 L --> G
 T --> G
 P --> AM[Alertmanager]
```

Logs slog JSON incluem IDs para correlação, com redaction e sem payload. Métricas RED/USE, fila/outbox/worker com labels de rota template, status e resultado. Não usar IDs como labels. Propagar W3C trace context via headers/atributos das mensagens, correlacionar consumo assíncrono. Limitar amostragem, cardinalidade e retenção; SQL registra operação sem parâmetros sensíveis. Adicionar componentes conforme orçamento.

Métricas planejadas: taxa/latência/erros/requests em andamento da API, queue depth e idade, outbox pendente, duração e resultados do worker, CPU/RAM/saturação, conexões/latência DB e cache hit/miss. Golden signals (latência, tráfego, erros, saturação) orientam dashboards por API, worker, Kubernetes, DB, Redis e SLO. Alertas iniciais a testar: erro elevado, latência acima do SLO, API indisponível, fila crescente, falhas do worker, reinicializações e saturação. SRE Agent fará probes HTTP concorrentes com context/deadline, verificação do worker e dependências, leitura client-go de recursos permitidos por RBAC, métricas Prometheus e logs, sem executar correções destrutivas. Cada alerta terá runbook e limiar validado por carga real do laboratório.

## Recuperação

```mermaid
flowchart TD
 A[Alerta ou falha] --> B{Dependência}
 B -->|API ou worker| C[Rollout ou retry limitado]
 B -->|SQS ou S3| D[Outbox pendente ou mensagem visível]
 B -->|PostgreSQL| E[Readiness falha e 503, preservar fila]
 B -->|Node ou MiniStack| F[Diagnóstico identidade e volumes]
 F --> G{Cluster independente íntegro?}
 G -->|sim| H[Start controlado e reconciliar Git]
 G -->|não| I[Runbook com autorização]
 C --> J[Validar HTTP, estado e métricas]
 D --> J
 E --> J
 H --> J
 I --> J
```

## AWS hipotética em produção

```mermaid
flowchart LR
 Client --> LB[ALB multi-AZ + TLS/WAF]
 LB --> E[EKS multi-AZ + réplicas]
 E --> DB[(RDS PostgreSQL Multi-AZ)]
 E --> R[(ElastiCache opcional)]
 E --> Q[SQS + DLQ]
 E --> S[(S3 privado)]
 E --> O[Observabilidade gerenciada]
```

Produção exigiria contas/VPCs reais, subnets privadas multi-AZ, identidades IAM por workload, TLS, secrets gerenciados, dados/backups criptografados, orçamento e auditoria. Serviços gerenciados têm características diferentes do simulador. Laboratório tem um host, um node candidato e um MiniStack: réplicas tratam parte das falhas de processo, não host/datastore/energia. Produção é exercício de arquitetura.

## Fronteiras verificadas na Fase 1A

```mermaid
flowchart LR
  H["Pulumi Python · WSL"] -->|"Loopback :4567"| M["MiniStack · AWS simulada"]
  M --> E["Metadados simulados de EKS e Node Group"]
  H -->|"kubectl com kubeconfig da PoC · :16544"| K["K3d pulumi-lab-poc"]
  K --> P["Deployment, Service, ConfigMap e PVC"]
  P --> V[("Volume Docker local")]
  P -->|"Service e EndpointSlice temporários · rede da PoC"| M
```

O K3d operacional existente usa a porta 16543. Esta PoC usa a porta 16544
e uma rede Docker própria. As referências desta página a Go, filas, dados e
observabilidade descrevem o desenho futuro. Uma arquitetura AWS de produção
poderia usar um EKS gerenciado, IAM e armazenamento próprios da nuvem,
em contas e redes separadas. Ela permanece hipotética e fora do laboratório.

## Fase 1B — Topologia operacional

```mermaid
flowchart LR
  W["WSL · Pulumi Python"] -->|"127.0.0.1:4567"| M["MiniStack · AWS simulada"]
  M --> E["EKS e Node Group simulados"]
  O["WSL · scripts e kubectl"] -->|"127.0.0.1:16545"| K["K3d pulumi-lab · K3s"]
  K --> A["Helm lab-web · NGINX 2 réplicas"]
  A -->|"DNS do Service ClusterIP"| S["EndpointSlice reconciliado no start"]
  S -->|"pulumi-lab-network"| M
  K --> D[("pulumi-lab-data")]
```

O Docker limita o tráfego da integração à rede do laboratório e ao
endpoint identificado. O Service tem endereço DNS estável para os pods.
O Pulumi e o Kubernetes têm ciclos de vida separados. A PoC e o
K3d anterior foram preservados com nomes e volumes distintos.

## Fase 1C — Fronteira de CI e publicação

A CI hospedada testa a infraestrutura Python/Bash e renderiza o chart
localmente no runner. Ela constrói NGINX uma vez, verifica vulnerabilidades
e transfere a imagem verificada para um job de publicação manual no GHCR.
O registry fornece a referência por digest. O K3d preserva seu modo
offline: carregar artefatos locais é uma operação separada da CI.
A adoção do digest pelo cluster exige deploy autorizado. A reconciliação
automática por ArgoCD permanece planejada. [Fase 1C](../fase-1c-ci-ghcr.md).

## Fase 1D — Uma autoridade para o NGINX

```mermaid
flowchart LR
  CI["GitHub Actions · build e Security Gate"] --> R["GHCR · imagem por digest"]
  G["GitHub main · chart e valores lab"] --> A["ArgoCD · render Helm e reconciliação"]
  A -->|"Somente no modo GitOps"| K["K3d · helm-lab · lab-web"]
  R --> K
  H["Helm CLI · imagem importada"] -->|"Somente no modo local"| K
```

A Application `lab-web` e a release Helm usam os mesmos nomes e namespace.
O tracking por anotação evita trocar labels e selectors. O AppProject
restringe o destino e os tipos de recursos. Os bindings do bootstrap
limitam escrita aos dois recursos existentes em `helm-lab`. A troca
entre os modos fica explícita no [guia GitOps](../../gitops/README.md).
O bootstrap continua condicionado aos gates de terceiros.
