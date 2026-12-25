#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck source=scripts/lifecycle.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lifecycle.sh"

ARGO_CHART_VERSION=10.20.14
ARGO_REPO=https://argoproj.github.io/argo-helm
ARGO_NAMESPACE=argocd
ARGO_APP=lab-web

argo() {
    kube -n "$ARGO_NAMESPACE" "$@"
}

application_manager() {
    local crd application
    crd="$(kube get crd applications.argoproj.io --ignore-not-found -o name)" || return 1
    if [[ -n "$crd" ]]; then
        # List by name even when the namespace has not been created.
        application="$(kube get applications.argoproj.io -A \
            --field-selector "metadata.name=$ARGO_APP" \
            -o 'jsonpath={range .items[*]}{.metadata.namespace}{"\n"}{end}')" || return 1
        if [[ -n "$application" ]]; then
            [[ "$application" == "$ARGO_NAMESPACE" ]] || return 1
            printf 'gitops\n'
            return
        fi
    fi
    printf 'local\n'
}

assert_local_management() {
    local manager
    manager="$(application_manager)" || die "Não foi possível verificar quem gerencia a aplicação."
    [[ "$manager" == local ]] || die "O ArgoCD gerencia lab-web. Use app-mode.sh local para transferir a responsabilidade."
}

argo_ready() {
    local component
    for component in statefulset/argocd-application-controller deployment/argocd-repo-server \
        deployment/argocd-server deployment/argocd-redis; do
        argo rollout status "$component" --timeout=150s --request-timeout=155s || return 1
    done
}

bootstrap_argocd() (
    require helm trivy
    local python="$LAB_ROOT/.venv/bin/python"
    [[ -x "$python" ]] || die "Prepare a .venv com requirements-dev.txt."
    local release archive work image
    local chart_args=(--repo "$ARGO_REPO" --version "$ARGO_CHART_VERSION")
    local values="$LAB_ROOT/gitops/bootstrap/values.yaml"
    valid_kubeconfig || die "API do K3d dedicado indisponível."
    release="$(timeout 20 helm --kubeconfig "$LAB_CONFIG" -n "$ARGO_NAMESPACE" list --all --filter '^argocd$' -o json)"
    if [[ "$release" != '[]' ]]; then
        python3 -c 'import json,sys; x=json.load(sys.stdin); assert len(x)==1 and x[0]["chart"]=="argo-cd-"+sys.argv[1] and x[0]["status"]=="deployed"' \
            "$ARGO_CHART_VERSION" <<< "$release" || die "Release ArgoCD existente difere da instalação esperada."
        argo_ready
        kube apply -f "$LAB_ROOT/gitops/projects/pulumi-lab.yaml"
        exit
    fi
    work="$(mktemp -d)"
    trap 'rm -f -- "$work/argo-cd-$ARGO_CHART_VERSION.tgz" "$work/rendered.yaml" "$work/images"; rmdir -- "$work"' EXIT
    timeout 60 helm pull argo-cd "${chart_args[@]}" --destination "$work"
    archive="$work/argo-cd-$ARGO_CHART_VERSION.tgz"
    timeout 40 helm template argocd "$archive" --namespace "$ARGO_NAMESPACE" -f "$values" > "$work/rendered.yaml"
    "$python" - "$work/rendered.yaml" > "$work/images" <<'PYTHON'
import sys
from pathlib import Path
import yaml

workloads = {"Deployment", "StatefulSet", "Job"}
images = {
    container["image"]
    for doc in yaml.safe_load_all(Path(sys.argv[1]).read_text())
    if doc and doc["kind"] in workloads
    for field in ("initContainers", "containers")
    if doc.get("spec", {}).get("replicas") != 0
    for container in doc["spec"]["template"]["spec"].get(field, [])
}
assert images
print(*sorted(images), sep="\n")
PYTHON
    while IFS= read -r image; do
        log "Verificando vulnerabilidades da imagem $image."
        timeout 180 trivy image --image-src remote --platform linux/amd64 --scanners vuln \
            --severity HIGH,CRITICAL --exit-code 1 "$image" ||
            die "O gate HIGH/CRITICAL bloqueou a instalação do ArgoCD."
    done < "$work/images"
    timeout 120 trivy config --severity HIGH,CRITICAL --exit-code 1 "$work/rendered.yaml" ||
        die "O gate de configuração bloqueou a instalação do ArgoCD."
    kube create namespace helm-lab --dry-run=client -o yaml | kube apply -f -
    timeout 540 helm --kubeconfig "$LAB_CONFIG" --namespace "$ARGO_NAMESPACE" \
        upgrade --install argocd "$archive" --create-namespace -f "$values" --wait --timeout 8m
    argo_ready
    kube apply -f "$LAB_ROOT/gitops/projects/pulumi-lab.yaml"
)

assert_published_gitops() {
    local head_sha path
    require git curl cmp
    head_sha="$(timeout 18 git ls-remote https://github.com/alexjcjunior/pulumi-lab.git refs/heads/main | cut -f1)"
    [[ "$head_sha" =~ ^[0-9a-f]{40}$ ]] || die "Não foi possível identificar a main pública."
    for path in gitops/projects/pulumi-lab.yaml gitops/applications/nginx.yaml gitops/environments/lab/nginx-values.yaml; do
        if ! curl -fsS --max-time 15 "https://raw.githubusercontent.com/alexjcjunior/pulumi-lab/$head_sha/$path" |
            cmp -s - "$LAB_ROOT/$path"; then
            die "Manifests GitOps ainda não disponíveis na main pública no mesmo conteúdo. Aguarde commit e push autorizados."
        fi
    done
}

wait_for_gitops_application() {
    argo wait "application/$ARGO_APP" --for='jsonpath={.status.sync.status}=Synced' --timeout=100s --request-timeout=110s
    argo wait "application/$ARGO_APP" --for='jsonpath={.status.health.status}=Healthy' --timeout=100s --request-timeout=110s
}
