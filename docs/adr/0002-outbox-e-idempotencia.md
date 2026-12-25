# ADR-002 — Entrega assíncrona

**Estado:** Proposta, Fase 3.

PostgreSQL fonte de verdade, migrations/constraints, transação report+outbox. Relay com lease, SQS standard, worker limitado, token/CAS de tentativa, upload imutável por tentativa, ACK após commit. DLQ para esgotamento/invalidez, redrive controlado. Redis apenas se métricas justificarem, fora de claims/escritas. [Arquitetura](../system-design/architecture.md)

Alternativas: dual write simples perde consistência; fila como única fonte dificulta consulta e idempotência; CDC aumenta infraestrutura antes da demanda; FIFO não substitui idempotência. Outbox exige polling, leases, índices, métricas e limpeza de órfãos.

Aceitação: rollback SQL, concorrência da chave, duplicata, crash antes/depois do upload/commit, visibility/ACK, DLQ/recuperação. Sem garantia exactly-once.
