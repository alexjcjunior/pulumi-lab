#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require docker
[[ -x .venv/bin/python ]] || die "Crie .venv e instale requirements.txt."

log "Iniciando MiniStack e preservando o container existente."
compose up -d --no-recreate ministack
for attempt in {1..15}; do
    if health --allow-missing-cluster; then
        exit 0
    else
        status=$?
    fi
    [[ "$status" != 2 ]] || die "Diagnostico com configuracao invalida."
    [[ "$attempt" == 15 ]] || sleep 2
done
die "Laboratorio indisponivel. Consulte o diagnostico e o INC-002."
