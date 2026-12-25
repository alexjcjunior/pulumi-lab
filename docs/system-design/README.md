# System Design — Reports Platform

**Fase 0 | 23/12/2026 | Proposta arquitetural**

A plataforma será um laboratório distribuído de relatórios sintéticos. O trabalho existente com Python, Pulumi, Bash, NGINX endurecido e CI permanece como base. A arquitetura proposta será validada em fases, com critérios observáveis.

## Documentos

- [Diagnóstico inicial](diagnostico.md)
- [Arquitetura](architecture.md)
- [Requisitos](requirements.md)
- [Capacity planning](capacity-planning.md)
- [Cenários de falha](failure-scenarios.md)
- [Trade-offs](trade-offs.md)
- [ADRs](../adr/README.md)
- [Roadmap](../../ROADMAP.md)

## Estrutura proposta

As pastas novas são planejadas; serão criadas quando suas responsabilidades entrarem em implementação.

```text
pulumi-lab/
  components/                    # IaC Python existente + futuros S3/SQS
  __main__.py
  ministack/
  scripts/                       # Bash e diagnóstico Boto3, futuros perfis
  tests/                         # Python existente
  docker/nginx/                  # imagem endurecida existente
  helm/nginx/                    # futuro proxy reverso
  apps/reports/
    cmd/api/
    cmd/worker/                  # inicialmente também relay outbox
    internal/config/
    internal/domain/
    internal/handler/
    internal/service/
    internal/repository/
    internal/queue/
    internal/storage/
    internal/middleware/
    internal/telemetry/
    migrations/
    openapi.yaml
    Dockerfile                   # targets API/worker
    go.mod
    go.sum
  apps/sre-agent/                # Fase 5
    cmd/
    internal/
    Dockerfile
    go.mod
    go.sum
  helm/reports/
  helm/sre-agent/
  platform/cluster/              # configuração cluster candidato
  platform/gitops/
  platform/observability/
  load-tests/
  docs/system-design/
  docs/adr/
  docs/runbooks/
```

## Exercícios progressivos

| Fase | Exercício | Evidência esperada |
| --- | --- | --- |
| 0 | Desenhar POST → banco → fila e identificar dual write; calcular backlog pela diferença chegada/consumo. | Explicar a inconsistência potencial. |
| 1 | Comparar stop/start e delete do cluster candidato com PVC marcador; ler execução CI e SHA. | Relatar ciclo de vida e limites. |
| 2 | Implementar net/http, slog e context; goroutine e channel limitados, SIGTERM e httptest. | Testes de concorrência, shutdown e saúde. |
| 3 | Implementar repository e outbox, depois worker; repetir mensagem. | Uma solicitação lógica por chave e uma conclusão observável por ID. |
| 4 | Medir latência/erros e seguir trace API → queue → worker. | Métricas sem labels ilimitadas e correlação por logs/traces. |
| 5 | Probes concorrentes no sre-agent com context, client-go e RBAC read-only. | Testar timeouts e autorização. |
| 6 | Carga limitada, remoção de um pod isolado, cálculo do error budget. | Runbook com hipótese, medição e recuperação. |

Perguntas de entrevista constam em [trade-offs](trade-offs.md). As versões e compatibilidade serão verificadas novamente na fase de implementação.
