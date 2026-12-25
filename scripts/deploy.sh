#!/usr/bin/env bash
set -Eeuo pipefail
# shellcheck source=scripts/gitops.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/gitops.sh"

if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
    printf 'Uso: %s\nImplanta a aplicação Helm no K3d dedicado.\n' "$0"
    exit 0
fi
[[ "$#" == 0 ]] || die "Uso: $0"
(( EUID != 0 )) || die "Execute sem sudo para usar as ferramentas do seu usuário."
require docker timeout kubectl helm trivy curl
docker_ready || die "Docker Engine indisponível."
lock_lifecycle
[[ "$(intent)" == RUNNING ]] || die "Inicie o laboratório antes de atualizar a aplicação."
valid_kubeconfig || die "API Kubernetes do K3d indisponível. Execute start-lab.sh."
ministack_service_ready || die "Endpoint interno não pronto. Execute start-lab.sh."
assert_local_management
deploy_application
ministack_from_app || die "O NGINX não alcança o MiniStack local."
smoke_test || die "Smoke test HTTP falhou."
