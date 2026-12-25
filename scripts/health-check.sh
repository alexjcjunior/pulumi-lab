#!/usr/bin/env bash
set -Eeuo pipefail
# shellcheck source=scripts/lifecycle.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lifecycle.sh"

case "${1:-}" in
    --help|-h) printf 'Uso: %s [--allow-missing-cluster]\nVerifica MiniStack e a API do K3d. A opção executa o diagnóstico do EKS legado.\n' "$0"; exit 0 ;;
    --allow-missing-cluster|'') [[ "$#" -le 1 ]] || die "Uso: $0 [--allow-missing-cluster]" ;;
    *) die "Uso: $0 [--allow-missing-cluster]" ;;
esac
require docker timeout curl
docker_ready || die "Docker Engine indisponível."
if ! verify_ministack || ! mini_ready; then die "MiniStack local indisponível."; fi
if [[ "${1:-}" == --allow-missing-cluster ]]; then
    health "$@"
    exit
fi
require kubectl
aws_simulated
valid_kubeconfig || die "API Kubernetes do K3d indisponível."
ministack_service_ready || die "Endpoint interno desatualizado. Execute start-lab.sh --profile core."
kube get nodes
if [[ "$(intent)" == RUNNING ]]; then ministack_from_app; fi
log "API do K3d: /readyz OK."
if [[ -n "${LAB_HTTP_URL:-}" ]]; then
    timeout 65 "$LAB_ROOT/.venv/bin/python" - <<'PYTHON'
import json
from scripts.health import Settings, http_check

settings = Settings.from_env()
result = http_check(settings.application_url, settings.timeout)
print(json.dumps({"application": result}))
raise SystemExit(not result["ok"])
PYTHON
fi
