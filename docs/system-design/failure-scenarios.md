# Cenários de falha e experimentos

Planejados, ainda sem execução. Dados sintéticos, contexto exclusivo e janelas controladas. Começar com mocks/integração e depois exercícios em cluster autorizado.

| Hipótese | Procedimento | Limite e métricas | Recuperação/critério |
| --- | --- | --- | --- |
| Pod API perdido | Remover um pod Reports autorizado | 1 por vez; HTTP erros, latência, readiness | Réplica substituta, medir indisponibilidade |
| Worker falha após PUT | Encerrar worker de teste antes de commit | 1 job, lease/visibility; duplicatas/órfãos | Redelivery conclui logicamente uma vez, token vencido não altera ponteiro |
| Duplicata | Enviar dois eventos com mesmo report_id/event_id | 2 mensagens; claims/efeitos | Um report terminal, duplicata ACK |
| Inválida | Enviar payload malformado à fila teste | 1 mensagem, maxReceiveCount finito | DLQ/quarentena sem alterar report alheio |
| DB indisponível | Interromper somente DB de teste | ≤60s, disponibilidade/backlog | Readiness 503, sem ACK inseguro, restart |
| Relay após envio | Injetar falha entre send e commit | 1 evento | Reenvio, consumidor idempotente |
| Redis indisponível | Bloquear acesso em teste | Latência DB/hit/miss | Fallback DB e timeout curto |
| SQS indisponível | Mock/proxy de teste | ≤60s, age/outbox | Relay reenvia; POST admitido só dentro do orçamento |
| S3 indisponível | Simular erro PUT | 1 job, 5 tentativas iniciais | Sem COMPLETED antes de commit, retry/DLQ |
| Deploy falho | Revisão inválida de teste | 1 release, tempo rollout | Git revert/digest anterior via Argo, HTTP |
| Saturação e fila | k6 0,2/s → 10/s ×60s | headroom ≥4 GiB, CPU e teto 1000 jobs/dia; RED/USE/backlog | Reduzir carga, respeitar 429, fila drena |
| HPA | Elevar carga dentro orçamento | 1–2 pods iniciais; CPU/DB pool | Escala/desscala; rever requests |
| Node/INC-002 | Stop/start do candidato autorizado | 1 cluster isolado; marcador/PVC/identidade/tempo | Dados, kubeconfig e node Ready preservados |
| DR disco | Exercício isolado com backup sintético autorizado | zero dados reais, restore separado | Medir RTO/RPO, checksums |

Para cada exercício criar registro com ID, hipótese, condição inicial, comportamento esperado, limites, procedimento, métricas reais, PASS/FAIL, recuperação, melhorias. Soak inicial 15–30 min, abortar por margem RAM/CPU/disco, erros e fila.

## Rascunhos de runbooks

- API: verificar /readyz, pods, rollout, logs por request ID e pool PostgreSQL. Imagem ruim → reverter digest no Git, Argo reconcilia. Validar HTTP e RED.
- Fila: observar outbox, oldest age, workers, latência S3/DB, receive/delete. Controlar admissão/concorrência; redrive DLQ somente após identificar causa e validar idempotência, lote limitado.
- INC-002: [registro existente](../incidente-eks-k3s.md), checar identidade/volumes/endpoint. K3d futuro tem lifecycle próprio. Recuperação destrutiva exige autorização, SRE Agent nunca aplica automaticamente.
- Dados: verificar escopo/schema/backup autorizado, validar token do datastore K3s, restore isolado primeiro, comparar contagens/checksums e reaplicar Git. RTO/RPO são hipóteses até prova.
