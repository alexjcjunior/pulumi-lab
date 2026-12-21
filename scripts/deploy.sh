#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require docker kubectl helm trivy

config="${LAB_KUBECONFIG:-$HOME/.kube/pulumi-lab-eks.yaml}"
[[ -r "$config" ]] || die "Gere o kubeconfig do laboratorio conforme o README."
[[ "$#" == 0 ]] || die "Uso: $0"
health "$@"
server="$(kubectl --kubeconfig "$config" config view --minify -o 'jsonpath={.clusters[0].cluster.server}')"
cluster_suffix="-us-east-1-pulumi-lab-eks"
container_names="$(docker ps --filter 'name=^/ministack-eks-' --format '{{.Names}}')"
matching=()
while IFS= read -r name; do
    if [[ "$name" == ministack-eks-*"$cluster_suffix" ]]; then
        matching+=("$name")
    fi
done <<<"$container_names"
[[ "${#matching[@]}" == 1 ]] || die "Esperado um unico container K3s do laboratorio."
port="$(docker port "${matching[0]}" 6443/tcp)"
[[ "$server" == https://127.0.0.1:* ]] || die "O kubeconfig deve apontar para o K3s local."
grep -Fxq "${server#https://}" <<<"$port" || die "O kubeconfig nao aponta para a porta do K3s do lab."
kubectl --kubeconfig "$config" --request-timeout=10s get --raw=/readyz
helm lint helm/nginx
image="$("$LAB_ROOT/.venv/bin/python" -c 'import yaml; from pathlib import Path; data = yaml.safe_load(Path("helm/nginx/values.yaml").read_text())["image"]; print(data["repository"] + ":" + data["tag"])')"
platform="$(docker image inspect "$image" --format '{{.Os}}/{{.Architecture}}')"
trivy image --scanners vuln --severity HIGH,CRITICAL --exit-code 1 "$image"
trivy config --severity HIGH,CRITICAL --exit-code 1 helm/nginx
log "Importando $image no containerd do K3s do laboratorio."
docker save --platform "$platform" "$image" | docker exec -i "${matching[0]}" ctr --namespace k8s.io images import --platform "$platform" -
helm --kubeconfig "$config" upgrade --install lab-web helm/nginx \
    --namespace helm-lab --create-namespace --atomic --wait --timeout 5m
kubectl --kubeconfig "$config" -n helm-lab rollout status deployment/lab-web-nginx --timeout=120s
