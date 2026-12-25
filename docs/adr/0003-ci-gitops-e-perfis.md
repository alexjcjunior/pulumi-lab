# ADR-003 — CI, autoridade GitOps e perfis

**Estado:** Proposta, Fases 1–6.

GitHub Actions valida/constrói/escaneia e, após autorização/gates, publica GHCR com SHA e digest. Default contents:read; packages:write somente publicação confiável via GITHUB_TOKEN. ArgoCD aplica estado versionado via PR, CI não aplica recursos gerenciados. Tags mutáveis e deploy simultâneo tornam rollback/ownership ambíguos.

Perfis core/data/app/gitops/monitoring/full evoluem scripts atuais com lock, identidade, grafo de dependências, escala e estado. Pausar autosync de módulo durante parada manual aprovada e reconciliar no start. Stack sempre ligada custa recursos; stop sem grafo gera falhas falsas.

Consequências: atualizar digests em PR, rollback por Git, secrets/kubeconfig fora do Git. Gate HIGH/CRITICAL e erros de scanner bloqueiam, MEDIUM/LOW documentados. [Orçamento](../system-design/capacity-planning.md). Aceitação: CI remota por SHA e prova de lifecycle dos perfis.

## Implementação local da Fase 1C

Uma imagem aprovada pelo gate é transferida entre jobs via artefato.
Checksum do arquivo e ID Docker ligam a imagem publicada ao build e ao
scan. Publicação explícita na main restringe a escrita no GHCR a um job.
O digest do registry é a unidade de promoção e rollback pelo Helm.
O modo local com K3d e o Helm permanecem disponíveis. ArgoCD ainda é uma
decisão para a Fase 1D. Veja os [critérios e evidências da Fase 1C](../fase-1c-ci-ghcr.md).

## Decisão de controle e segurança da Fase 1D

O ArgoCD é provisionado por Helm, mas usa o chart apenas para renderizar
`lab-web`. A CLI Helm conserva a release e o histórico para a volta ao
modo local. Tracking por anotação, sync inicial manual e prune desabilitado
preservam o Deployment e o Service existentes. A autoridade muda via
comando explícito e é verificada pelos scripts de operação.

A troca de réplicas por Git só será considerada validada depois de sync real
da `main` autorizada. Gates HIGH/CRITICAL também bloqueiam o bootstrap de
imagens de terceiros. O [relatório da Fase 1D](../fase-1d-argocd-gitops.md)
registra as versões testadas e a pendência de instalação.
