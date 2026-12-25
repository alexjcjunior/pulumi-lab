#!/usr/bin/env bash
set -Eeuo pipefail
# shellcheck source=scripts/gitops.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/gitops.sh"

case "${1:-}" in
    --help|-h) printf 'Uso: %s\nExibe estado, réplicas e consumo de recursos do Pulumi Lab.\n' "$0"; exit 0 ;;
    '') [[ "$#" == 0 ]] || die "Uso: $0" ;;
    *) die "Uso: $0" ;;
esac
require docker timeout kubectl awk free
if ! docker_ready; then
    printf 'Docker: indisponível\nEstado geral: ERROR\n'
    exit 2
fi
printf 'Docker: operacional\n'
if ! mini="$(container_state "$MINISTACK")" || ! k3s="$(container_state "$K3S")"; then
    printf 'Estado geral: ERROR\n'
    exit 2
fi
mode="$(intent)"
printf 'MiniStack (AWS simulada): %s\nK3d pulumi-lab: %s\nIntenção registrada: %s\n' "$mini" "$k3s" "$mode"
state=DEGRADED
if [[ "$mini" == running && "$k3s" == running ]] && verify_ministack && mini_ready && valid_kubeconfig && ministack_service_ready; then
    printf 'Kubernetes: /readyz OK\n'
    if report="$(aws_simulated)" && current="$(workloads)" && manager="$(application_manager)"; then
        printf '%s\n' "$report"
        printf 'NAMESPACE\tTIPO\tNOME\tDESEJADAS\tREADY\tATUAIS\n%s\n' "$current"
        printf 'Autoridade do NGINX: %s\n' "$manager"
        if [[ "$manager" == gitops ]]; then
            argo get "application/$ARGO_APP" -o 'custom-columns=APP:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'
        fi
        if [[ "$mode" == SOFT_STOPPED ]] && { [[ -z "$current" ]] || all_zero "$current"; } &&
            [[ "$(cut -f1-3 <<< "$current" | sort)" == "$(saved_replicas | cut -f1-3 | sort)" ]]; then
            state=SOFT_STOPPED
        elif [[ "$mode" == CORE_RUNNING ]] && { [[ "$manager" == gitops || -z "$current" ]] || all_zero "$current"; }; then
            state=CORE_RUNNING
        elif [[ "$mode" == RUNNING ]] && all_ready "$current"; then
            state=RUNNING
        fi
    else
        log "Falha no diagnóstico dos serviços."
    fi
elif [[ "$mode" == STOPPED && ( "$mini" == exited || "$mini" == absent ) && ( "$k3s" == absent || "$k3s" == exited || "$k3s" == created ) ]]; then
    printf 'Kubernetes: desligamento intencional\n'
    state=STOPPED
else
    printf 'Kubernetes: indisponível ou identidade não confirmada\n'
    if [[ "$mini" == running ]] && verify_ministack; then aws_simulated || true; fi
fi
snapshot="$(saved_replicas)"
if [[ -n "$snapshot" ]]; then
    printf 'Replicas registradas para restauracao (namespace, tipo, nome, quantidade):\n%s\n' "$snapshot"
fi
resources "atual"
printf 'Estado geral: %s\n' "$state"
if [[ "$state" == DEGRADED ]]; then exit 1; fi
