#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require docker kubectl helm

config="${LAB_KUBECONFIG:-$HOME/.kube/pulumi-lab.kubeconfig}"
[[ -r "$config" ]] || die "Gere o kubeconfig do laboratorio conforme o README."
[[ "$#" == 0 ]] || die "Uso: $0"
health "$@"
server="$(kubectl --kubeconfig "$config" config view --minify -o 'jsonpath={.clusters[0].cluster.server}')"
cluster_suffix="-${AWS_DEFAULT_REGION:-us-east-1}-${LAB_EKS_CLUSTER:-pulumi-lab-eks}"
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
helm --kubeconfig "$config" upgrade --install nginx helm/nginx \
    --namespace lab --create-namespace --wait --timeout 3m
kubectl --kubeconfig "$config" -n lab rollout status deployment/nginx-nginx --timeout=60s
