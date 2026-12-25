#!/usr/bin/env bash
set -Eeuo pipefail
# shellcheck source=scripts/gitops.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/gitops.sh"

if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
    printf 'Uso: %s [--profile core|app|gitops|full]\ncore inicia MiniStack e K3d; app inicia NGINX; gitops prepara ArgoCD; full inicia os componentes provisionados.\n' "$0"
    exit 0
fi
parse_profile start "$@"
(( EUID != 0 )) || die "Execute sem sudo para usar as ferramentas do seu usuário."
require docker timeout k3d kubectl helm curl getent awk free
docker_ready || die "Docker Engine indisponível."
lock_lifecycle

if ! timeout 5 getent ahostsv4 registry-1.docker.io >/dev/null ||
    ! status="$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' https://registry-1.docker.io/v2/)"; then
    log "Docker Hub indisponível. Tentando usar imagens locais."
else
    log "Docker Hub HTTP $status."
fi

if [[ "$(container_state "$MINISTACK")" != running ]]; then
    guard_ministack_transition
    log "Iniciando o MiniStack."
    compose up -d --no-recreate ministack
fi
verify_ministack || die "Identidade do MiniStack não confirmada."
wait_until "MiniStack não respondeu na porta 4567." mini_ready
aws_simulated

case "$(container_state "$K3S")" in
    absent)
        if [[ -e "$LAB_STATE" || -e "$LAB_CONFIG" ]] ||
            timeout 10 docker volume inspect "$K3D_VOLUME" >/dev/null 2>&1; then
            die "Node K3d ausente com estado local existente. Diagnostique antes de recriar."
        fi
        log "Criando o cluster K3d dedicado."
        timeout 300 k3d cluster create --config "$LAB_ROOT/k3d/pulumi-lab.yaml" --no-rollback
        ;;
    exited|created)
        verify_k3s || die "Identidade ou volume do K3d não confirmado."
        timeout 180 k3d cluster start "$K3D_CLUSTER" --wait
        ;;
    running) ;;
    *) die "Estado inesperado do node K3d." ;;
esac

wait_until "API do K3d indisponível." refresh_kubeconfig
kube wait --for=condition=Ready "node/$K3S" --timeout=120s --request-timeout=130s

reconcile_ministack_service
ministack_service_ready || die "Endpoint interno do MiniStack indisponível."

manager="$(application_manager)" || die "Não foi possível identificar a autoridade de lab-web."
if [[ "$LAB_PROFILE" == gitops ]]; then
    bootstrap_argocd
    log "ArgoCD pronto. Use app-mode.sh gitops somente após a publicação dos manifests."
fi
if [[ "$LAB_PROFILE" == core || "$LAB_PROFILE" == gitops ]]; then
    current="$(workloads)"
    if [[ "$(intent)" != RUNNING ]] || ! all_ready "$current"; then
        write_intent CORE_RUNNING "$(saved_replicas)"
    fi
    "$LAB_ROOT/scripts/status.sh"
    exit
fi

if [[ "$manager" == gitops ]]; then
    wait_for_gitops_application || die "ArgoCD ainda não informou Synced e Healthy. Use status.sh para o diagnóstico."
    smoke_test || die "Smoke test HTTP falhou."
    ministack_from_app || die "Acesso ao EC2 simulado falhou."
    write_intent RUNNING
    "$LAB_ROOT/scripts/status.sh"
    exit
fi

release="$(lab_helm list --all --filter '^lab-web$' --short)"
if [[ -z "$release" ]]; then
    [[ -z "$(saved_replicas)" ]] || die "O Helm não encontrou a release com réplicas salvas."
    deploy_application
else
    ensure_image
fi

snapshot="$(saved_replicas)"
case "$(intent)" in
    CORE_RUNNING|STOPPED|SOFT_STOPPED|STOPPING|STARTING)
        if [[ -n "$snapshot" ]]; then
            check_autoscaling || die "Restauração bloqueada por autoscaling."
            write_intent STARTING "$snapshot"
            scale_snapshot "$snapshot" restore
        fi
        ;;
    RUNNING) ;;
    *) die "Estado local inesperado. Consulte status.sh." ;;
esac
current="$(workloads)"
all_ready "$current" || die "Aplicações indisponíveis ou réplicas insuficientes."
smoke_test || die "Smoke test HTTP falhou."
ministack_from_app || die "Acesso do NGINX ao endpoint EC2 simulado falhou."
write_intent RUNNING
"$LAB_ROOT/scripts/status.sh"
