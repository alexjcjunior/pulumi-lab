# Diagnóstico do ArgoCD no K3d

O alvo é o cluster `pulumi-lab`. Use o kubeconfig dedicado em todos os
comandos. A interface fica disponível quando o gate aprovar as imagens,
o perfil `gitops` instalar os componentes e o servidor estiver pronto.

```bash
LAB_KUBECONFIG="$HOME/.kube/pulumi-lab.yaml"
kubectl --kubeconfig "$LAB_KUBECONFIG" config current-context
kubectl --kubeconfig "$LAB_KUBECONFIG" -n argocd get pods,svc
kubectl --kubeconfig "$LAB_KUBECONFIG" -n argocd port-forward \
  --address 127.0.0.1 svc/argocd-server 8089:443
```

Abra `https://127.0.0.1:8089`. Confira o certificado local antes de
confiar nele. A autenticação com o usuário inicial `admin` exige a senha
gerada na instalação. Consulte-a somente no seu terminal, fora de
gravações e relatórios:

```bash
kubectl --kubeconfig "$HOME/.kube/pulumi-lab.yaml" -n argocd \
  get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 --decode
printf '\n'
```

| Sintoma | Verificação |
| --- | --- |
| Namespace ausente após bootstrap | Leia o primeiro erro do gate. Requisite uma versão corrigida antes de tentar novamente. |
| Serviço da interface indisponível | Confira pods e rollout do `deployment/argocd-server`. A porta 8089 só existe enquanto o port-forward estiver ativo. |
| Erro de comparação | Confira revisões, URL Git e caminho do chart. Examine os logs do `deployment/argocd-repo-server`. |
| Denied pelo projeto ou RBAC | Confira se o AppProject permite o namespace e os tipos renderizados. Verifique Roles e bindings em `helm-lab` e os logs do `statefulset/argocd-application-controller`. |
| Sync OK e Health degradado | Verifique eventos, logs e probes do NGINX. Confirme digest no GHCR e o `imageID` dos pods. |
| OutOfSync após pausa | Confira a anotação de suspensão e a política de autosync. Use `app-mode.sh resume` quando a janela de intervenção terminar. |

```bash
kubectl --kubeconfig "$HOME/.kube/pulumi-lab.yaml" -n argocd \
  logs deployment/argocd-repo-server --tail=100
kubectl --kubeconfig "$HOME/.kube/pulumi-lab.yaml" -n argocd \
  get application lab-web -o custom-columns='SYNC:.status.sync.status,HEALTH:.status.health.status,REVISION:.status.sync.revision'
```

O modo local continua disponível sem ArgoCD. Para evitar que os dois
mecanismos alterem o mesmo Deployment, use `app-mode.sh status` e a
transição declarada no [guia GitOps](../../gitops/README.md).
