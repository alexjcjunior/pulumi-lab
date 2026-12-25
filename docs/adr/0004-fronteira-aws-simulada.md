# ADR-004 — Fronteira AWS simulada

**Estado:** Proposta, Fase 3 (conectividade Fase 1).

Pulumi Python e Boto3 administram AWS simulada exclusivamente em 127.0.0.1:4567. Novos S3/SQS/DLQ/IAM preservam configuração e recursos existentes. Pods Go usam DNS privado dedicado do MiniStack, endpoint explícito por serviço e allowlist, credentials fictícias, sem fallback AWS real, proxy ou metadata. Secrets locais sem copiar credenciais reais.

Antes de provisionar, provar suporte da versão instalada a S3 put/get/delete/bucket privado, SQS send/receive/delete/visibility/long polling/redrive/DLQ, IAM e enforcement. Se semântica ausente, documentar lacuna e usar mock ou revisar desenho. IAM simulado não comprova enforcement real.

Alternativas: mocks puros úteis mas não substituem integração; serviços AWS reais têm custo/credenciais fora de escopo. Produção teria IAM por workload, TLS, criptografia e serviços gerenciados. Aceitação: preview explícito, integração local, nenhum destino AWS real.
