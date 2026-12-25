#!/usr/bin/env bash
set -Eeuo pipefail
# shellcheck source=scripts/gitops.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/gitops.sh"

if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
    printf 'Uso: %s status|gitops|local|pause|resume\n' "$0"
    exit 0
fi
[[ "$#" == 1 ]] || die "Consulte --help."
case "$1" in
    status|gitops|local|pause|resume) ;;
    *) die "Consulte --help." ;;
esac
require docker kubectl timeout
lock_lifecycle
valid_kubeconfig || die "Inicie o core do Pulumi Lab antes de mudar a autoridade."
manager="$(application_manager)" || die "Não foi possível identificar a autoridade da aplicação."

case "$1" in
    status) printf '%s\n' "$manager" ;;
    gitops)
        if [[ "$manager" == gitops ]]; then
            log "ArgoCD já é o responsável por lab-web."
            exit
        fi
        assert_published_gitops
        argo_ready || die "Inicie o perfil gitops antes da transferência."
        kube -n helm-lab get deployment/lab-web-nginx service/lab-web-nginx >/dev/null
        kube apply -f "$LAB_ROOT/gitops/projects/pulumi-lab.yaml"
        kube apply -f "$LAB_ROOT/gitops/applications/nginx.yaml"
        log "Autoridade transferida. Confira o diff no ArgoCD e faça o sync manual sem prune."
        ;;
    pause|resume)
        [[ "$manager" == gitops ]] || die "lab-web está em modo local."
        if [[ "$1" == pause ]]; then
            argo annotate --overwrite "application/$ARGO_APP" argocd.argoproj.io/skip-reconcile=true
            log "Novas reconciliações suspensas. Aguarde operações que já tenham iniciado."
        else
            argo annotate "application/$ARGO_APP" argocd.argoproj.io/skip-reconcile-
        fi
        ;;
    local)
        if [[ "$manager" == local ]]; then
            log "lab-web já está em modo local."
            exit
        fi
        require helm trivy curl
        timeout 30 helm lint helm/nginx
        ensure_image --scan
        argo annotate --overwrite "application/$ARGO_APP" argocd.argoproj.io/skip-reconcile=true
        phase="$(argo get "application/$ARGO_APP" -o 'jsonpath={.status.operationState.phase}')"
        operation="$(argo get "application/$ARGO_APP" -o 'jsonpath={.operation}')"
        [[ -z "$operation" && "$phase" != Running && "$phase" != Terminating ]] ||
            die "Há operação em andamento. Aguarde a conclusão antes de transferir."
        finalizers="$(argo get "application/$ARGO_APP" -o 'jsonpath={.metadata.finalizers[*]}')"
        [[ -z "$finalizers" ]] || die "Application com finalizer. Consulte o runbook antes de transferir."
        argo delete "application/$ARGO_APP" --cascade=orphan --wait --timeout=60s
        deploy_application
        smoke_test || die "Falha no teste HTTP em modo local."
        write_intent RUNNING
        ;;
esac
