#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require docker

log "Containers e portas do MiniStack:"
compose ps -a ministack >&2
docker ps -a --filter 'name=^/ministack-eks-' --format '{{.Names}} {{.Status}} {{.Ports}}' >&2
if command -v pulumi >/dev/null; then
    log "Stacks no backend Pulumi atual:"
    pulumi stack ls >&2 || log "Nao foi possivel consultar o backend."
fi
health "$@"
