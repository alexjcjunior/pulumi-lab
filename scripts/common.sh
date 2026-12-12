#!/usr/bin/env bash
# shellcheck shell=bash

LAB_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$LAB_ROOT" || exit 2

log() { printf '%s\n' "$*" >&2; }
die() { log "$*"; exit 2; }

require() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null || die "Dependencia indisponivel: $tool"
    done
}

compose() {
    docker compose -f "$LAB_ROOT/ministack/docker-compose.yml" "$@"
}

health() {
    local python="$LAB_ROOT/.venv/bin/python"
    [[ -x "$python" ]] || die "Crie .venv e instale requirements.txt."
    "$python" -m scripts.health "$@"
}

confirm() {
    local answer
    [[ -t 0 ]] || die "A confirmacao exige um terminal interativo."
    read -r -p "$1 Digite SIM: " answer || die "Confirmacao interrompida."
    [[ "$answer" == SIM ]] || die "Operacao cancelada."
}
