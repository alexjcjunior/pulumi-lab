#!/usr/bin/env bash
set -Eeuo pipefail
# shellcheck source=scripts/gitops.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/gitops.sh"

if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
    printf 'Uso: %s [--soft | --profile core|app|gitops|full]\napp/--soft pausa o NGINX. core/gitops/full param o K3d e MiniStack com suas dependências. Padrão full.\n' "$0"
    exit 0
fi
parse_profile stop "$@"
(( EUID != 0 )) || die "Execute sem sudo para usar as ferramentas do seu usuário."
require docker timeout awk free
docker_ready || die "Docker Engine indisponível."
lock_lifecycle

mini_state="$(container_state "$MINISTACK")"
k3s_state="$(container_state "$K3S")"
snapshot="$(saved_replicas)"
if [[ "$LAB_PROFILE" == app ]]; then
    [[ "$mini_state" == running && "$k3s_state" == running ]] || die "MiniStack ou K3d indisponível. Consulte status.sh."
else
    guard_ministack_transition
    if [[ "$k3s_state" != absent ]]; then
        require k3d
        verify_k3s || die "Identidade ou volume do K3d não confirmado."
    fi
fi

resources "antes"
if [[ "$k3s_state" == running ]]; then
    require kubectl
    refresh_kubeconfig || die "API Kubernetes indisponível."
    manager="$(application_manager)" || die "Não foi possível identificar a autoridade de lab-web."
else
    manager=local
fi
if [[ "$manager" == gitops && "$LAB_PROFILE" == app ]]; then
    die "A parada parcial é reservada ao modo local. Use app-mode.sh pause para suspender a reconciliação, ou desligue o core."
fi
if [[ "$manager" == gitops ]]; then
    snapshot=""
    stop_port_forwards
    log "Estado desejado do GitOps preservado. O K3d será parado sem ajustar réplicas."
fi
if [[ "$manager" == local ]]; then
    case "$k3s_state" in
        running)
            check_autoscaling || die "Desligamento bloqueado por autoscaling."
            current="$(workloads)"
            if [[ -n "$current" ]]; then
                if [[ -z "$snapshot" || "$(intent)" == RUNNING ]]; then
                    snapshot="$(cut -f1-4 <<< "$current")"
                else
                    snapshot="$(awk -F '\\t' 'NR==FNR {seen[$1 FS $2 FS $3]=1; print; next} !seen[$1 FS $2 FS $3] {print}' \
                        <(printf '%s\n' "$snapshot") <(cut -f1-4 <<< "$current"))"
                fi
                write_intent STOPPING "$snapshot"
                scale_snapshot "$snapshot" zero
                wait_until "Ainda existem réplicas em execução." workloads_scaled_down
            fi
            stop_port_forwards
            ;;
        absent|created|exited) ;;
        *) die "Estado inesperado do node K3d." ;;
    esac
fi

if [[ "$LAB_PROFILE" == app ]]; then
    write_intent SOFT_STOPPED "$snapshot"
    resources "depois"
    log "SOFT_STOPPED: aplicações em zero. MiniStack e K3d ativos."
    exit 0
fi
if [[ "$k3s_state" == running ]]; then
    write_intent STOPPING "$snapshot"
    timeout 180 k3d cluster stop "$K3D_CLUSTER"
    [[ "$(container_state "$K3S")" == exited ]] || die "K3d não parou."
    log "K3d desligado."
fi
if [[ "$mini_state" == running ]]; then
    guard_ministack_transition
    compose stop ministack
    [[ "$(container_state "$MINISTACK")" == exited ]] || die "MiniStack não parou."
    log "MiniStack desligado."
fi
write_intent STOPPED "$snapshot"
resources "depois"
log "STOPPED: volumes, kubeconfig e estado Pulumi preservados."
