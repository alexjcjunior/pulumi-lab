# Rollback GitOps do NGINX

1. Confirme que `./scripts/app-mode.sh status` retorna `gitops` e identifique
   a revisão sincronizada e o último digest conhecido como saudável.
2. Reverta no Git a mudança de configuração que causou a falha. Use uma
   branch e PR revisados, mantendo a alteração restrita aos valores ou
   chart necessários. Aguarde autorização para publicar ou mesclar.
3. Após a revisão corrigida entrar na branch observada, verifique o diff
   no ArgoCD. Em modo manual, sincronize sem prune. Se a sincronização
   automática estiver ativa, acompanhe a reconciliação da revisão revertida.
4. Confirme `Synced`, `Healthy`, duas réplicas e os `imageID` esperados.
   Verifique as probes e HTTP 200 via port-forward do Service.

```bash
kubectl --kubeconfig "$HOME/.kube/pulumi-lab.yaml" -n argocd get application lab-web \
  -o custom-columns='SYNC:.status.sync.status,HEALTH:.status.health.status,REVISION:.status.sync.revision'
kubectl --kubeconfig "$HOME/.kube/pulumi-lab.yaml" -n helm-lab rollout status deployment/lab-web-nginx
```

O rollback em Git altera o estado desejado que o ArgoCD continuará
reconciliando. `helm rollback` reusa revisões registradas nos Secrets
da release Helm. Reserve o segundo comando ao modo local. Uma alteração
direta no cluster sob autosync pode ser revertida pelo controlador.

Se precisar voltar ao modo local durante o diagnóstico, suspenda novas
reconciliações, aguarde a operação ativa terminar e execute
`app-mode.sh local`. A transição preserva recursos e reativa a
release local sem desinstalar o NGINX.
