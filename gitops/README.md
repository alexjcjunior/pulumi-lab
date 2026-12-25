# GitOps do Pulumi Lab

O ArgoCD tem uma instância não HA de uso local. O chart oficial e a versão
do aplicativo são fixados no bootstrap. A API e a interface do ArgoCD
ficam em um Service ClusterIP com TLS. O acesso via port-forward usa o
kubeconfig do K3d definitivo.

| Caminho | Função |
| --- | --- |
| `bootstrap/values.yaml` | Configuração da instalação, componentes, limites de recursos e RBAC no destino |
| `projects/pulumi-lab.yaml` | AppProject com um repositório, um namespace e os tipos Deployment e Service |
| `applications/nginx.yaml` | Application `lab-web` no namespace `argocd`, apontando para `main` |
| `environments/lab/nginx-values.yaml` | Overrides do chart, com duas réplicas e digest do GHCR |

`./scripts/start-lab.sh --profile gitops` inicia o core e executa o bootstrap
após os gates. O bootstrap aplica o AppProject. A Application fica separada
para a transferência explícita de responsabilidade.

Depois que os manifests revisados estiverem publicados na `main` e a
instalação passar nos gates, inicie o NGINX local e execute
`./scripts/app-mode.sh gitops`. Confira o diff e sincronize manualmente
com prune desabilitado. O script exige que os manifests locais coincidam
com a versão pública da `main`. O CLI Helm deixa de gerenciar a aplicação
enquanto a Application existir.

`app-mode.sh pause` suspende novas reconciliações via anotação. Aguarde
qualquer operação em andamento antes de intervir. `resume` reativa o
processamento e preserva a política de sincronização. Para retornar
ao modo local, use `app-mode.sh local`, que pausa, verifica ociosidade e
ausência de finalizer, remove somente a Application sem cascata e
reaplica o chart local. O histórico da release Helm e seus recursos
permanecem durante o modo GitOps.

Consulte o [relatório da Fase 1D](../docs/fase-1d-argocd-gitops.md) e os
runbooks antes da transferência.
