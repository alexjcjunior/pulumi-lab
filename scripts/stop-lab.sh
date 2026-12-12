#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require docker

confirm "Parar MiniStack? A recuperacao do K3s apos desligamento esta em investigacao."
compose stop ministack
compose ps -a ministack
