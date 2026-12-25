# Diagnóstico da Fase 0

Coleta em 23/12/2026, somente leitura de infraestrutura. Os dados representam a sessão, sem teste de carga.

## Git e CI

- Branch local feature/devsecops-hardening no commit 3643ab2 (hardening NGINX e segurança), remoto confirmado via API pública GitHub no mesmo SHA; main local/remoto ca0de01.
- Alterações locais preexistentes: README, docs/incidente-eks-k3s.md, scripts/common.sh, deploy.sh, health-check.sh, start-lab.sh, status.sh e stop-lab.sh. Não rastreados: docs/gerenciamento-laboratorio.md e scripts/lifecycle.sh. A Fase 0 preserva esses arquivos.
- Workflow existente: Helm, Python/Bash e security, gate final HIGH/CRITICAL; triggers push main, PR main e dispatch. A API pública retornou zero runs filtrados por feature/devsecops-hardening. CI remota para esse SHA permanece pendente. Git no WSL falhou ao resolver github.com; API HTTP do Windows confirmou refs.
- Última evidência local, de 21/12: 17 Pytest, Ruff, ShellCheck, Helm e gates Trivy aprovados; zlib/Pytest MEDIUM e UID/GID 101 LOW documentados. DB Trivy indicava atualização 21/12 e próxima 22/12. Revalidar na Fase 1, sem alegar resultado remoto.
- Go não apareceu no PATH consultado e não há código Go versionado. Selecionar versão suportada na Fase 2 pela [política oficial](https://go.dev/doc/devel/release); em 23/12 a documentação lista Go 1.27.5 e 1.26.12 como patches recentes das linhas suportadas.

## Infraestrutura

| Item | Evidência |
| --- | --- |
| Docker | Engine 29.10.1 respondeu. |
| MiniStack | ministack-pulumi parado com Exit 0 há dois dias; configuração host 127.0.0.1:4567. |
| K3s gerenciado | Container pulumi-lab-eks ausente; /readyz não validado nesta sessão. |
| Volumes | pulumi-lab-ministack-state e pulumi-lab-ministack-s3 existem, driver local. |
| Pulumi | Stack dev atual com 33 registros, última atualização em 21/12; último preview histórico 32 unchanged, sem refresh hoje. |
| Ferramentas | Python 3.12.3, venv existente, Helm 3.19.0, Trivy 0.76.0; .venv 454 MiB. |
| Outro laboratório | devops-lab-control-plane apareceu ativo no inventário global; fora das operações da Fase 0. |

O INC-002 foi reproduzido no desligamento geral de 21/12. Hoje o MiniStack está parado; o estado ACTIVE do EKS não foi consultado. A leitura anterior da imagem demonstrou remoção de K3s e volumes anônimos no shutdown e descarte do ID Docker no estado EKS persistido. Consulte [INC-002](../incidente-eks-k3s.md) e [gerenciamento](../gerenciamento-laboratorio.md).

## Baseline

| Métrica | Antes da elaboração | Depois |
| --- | ---: | ---: |
| vCPU WSL | 8 | 8 |
| CPU WSL (1 s) | 5,8% | 4,9% |
| RAM total WSL | 15971 MiB | 15971 MiB |
| RAM usada | 1622 MiB | 1616 MiB |
| RAM disponível | 14348 MiB | 14355 MiB |
| Disco WSL | 17 GiB usados, 940 GiB livres | 17 GiB usados, 940 GiB livres |

A primeira leitura após entrada na sessão indicava 778 MiB usados; a tabela usa a medição após consultas iniciais. O host inclui atividades de outros projetos. Docker system df global reportou 3,037 GB imagens, 157,6 MB contêineres, 4,002 GB volumes e 405,8 MB cache, total compartilhado.

## Pendências

- Recuperação e migração Kubernetes somente em fase autorizada.
- Verificar DNS WSL antes de downloads/GHCR/CI.
- Preview Pulumi e provas S3/SQS/IAM, consumo do cluster candidato.
- Confirmar CI remota para o SHA que efetivamente inclui alterações aprovadas.

Ao concluir os documentos, git diff --check passou, 13 documentos e seus links locais foram conferidos, com 9 blocos Mermaid balanceados. A sintaxe Mermaid não foi renderizada por ferramenta externa. MiniStack continuou parado e K3s gerenciado ausente. Sem instalação, start, Pulumi up/destroy, commit ou publicação nesta fase.
