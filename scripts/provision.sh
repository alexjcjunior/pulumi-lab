#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require docker pulumi
[[ "$#" == 0 || ( "$#" == 1 && "$1" == --preview-only ) ]] || die "Uso: $0 [--preview-only]"

# shellcheck source=env.sh
source "$LAB_ROOT/env.sh"
[[ -x .venv/bin/python ]] || die "Crie .venv conforme o README."
[[ -f Pulumi.dev.yaml ]] || die "Crie Pulumi.dev.yaml conforme o README."
log "Validando que todos os endpoints configurados do provider apontam ao simulador."
expected="$(printf '%s\n' '{"ec2":"http://localhost:4567","eks":"http://localhost:4567","iam":"http://localhost:4567","s3":"http://localhost:4567","sqs":"http://localhost:4567","sts":"http://localhost:4567","dynamodb":"http://localhost:4567"}')"
actual="$(pulumi config get aws:endpoints --stack dev --json)"
EXPECTED_ENDPOINTS="$expected" ACTUAL_ENDPOINTS="$actual" .venv/bin/python - <<'PY'
import json
import os
import sys

expected = json.loads(os.environ["EXPECTED_ENDPOINTS"])
response = json.loads(os.environ["ACTUAL_ENDPOINTS"])
actual = response.get("objectValue", response.get("value")) if isinstance(response, dict) else response
if isinstance(actual, str):
    actual = json.loads(actual)
if actual != [expected]:
    sys.exit("Endpoints diferentes do exemplo local. Revise Pulumi.dev.yaml.")
PY

if [[ "${1:-}" == --preview-only ]]; then
    pulumi preview --stack dev --diff
    exit 0
fi
health --allow-missing-cluster
pulumi preview --stack dev --diff
confirm "Aplicar as alteracoes exibidas para o stack dev?"
pulumi up --stack dev --diff
health
