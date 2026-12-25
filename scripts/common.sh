#!/usr/bin/env bash
# shellcheck shell=bash

LAB_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$LAB_ROOT" || exit 2
export PATH="$PATH:$HOME/.local/bin:$HOME/.pulumi/bin"

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >&2; }
die() { log "$*"; exit 2; }

require() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null || die "Dependência indisponível: $tool"
    done
}

compose() {
    timeout 120 docker compose -f "$LAB_ROOT/ministack/docker-compose.yml" "$@"
}

# Diagnose the simulated EKS and its legacy runtime independently of K3d.
health() {
    local python="$LAB_ROOT/.venv/bin/python"
    [[ -x "$python" ]] || die "Crie .venv e instale requirements.txt."
    "$python" -m scripts.health "$@"
}

confirm() {
    local answer
    [[ -t 0 ]] || die "A confirmação exige um terminal interativo."
    read -r -p "$1 Digite SIM: " answer || die "Confirmação interrompida."
    [[ "$answer" == SIM ]] || die "Operação cancelada."
}

import_image() {
    local container="$1" image="$2" platform
    platform="$(timeout 15 docker image inspect "$image" --format '{{.Os}}/{{.Architecture}}')"
    log "Importando $image no containerd de $container."
    timeout 120 docker save --platform "$platform" "$image" |
        timeout 120 docker exec -i "$container" ctr --namespace k8s.io images import --platform "$platform" -
}
