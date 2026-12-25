#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck source=scripts/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

LAB_CONFIG="$HOME/.kube/pulumi-lab.yaml"
LAB_STATE_DIR="$HOME/.local/state/pulumi-lab"
LAB_STATE="$LAB_STATE_DIR/definitive-lifecycle.tsv"
MINISTACK="ministack-pulumi"
LEGACY_K3S="ministack-eks-000000000000-us-east-1-pulumi-lab-eks"
K3D_CLUSTER=pulumi-lab
K3D_PORT=16545
LAB_NETWORK=pulumi-lab-network
K3D_VOLUME=pulumi-lab-data
K3S="k3d-$K3D_CLUSTER-server-0"
LAB_IMAGE="pulumi-lab-nginx:1.0.0"
export AWS_ENDPOINT_URL=http://127.0.0.1:4567 AWS_DEFAULT_REGION=us-east-1 LAB_EKS_CLUSTER=pulumi-lab-eks

trap 'log "Operação interrompida na linha $LINENO (código $?). Consulte status.sh."' ERR

docker_ready() {
    timeout 10 docker info --format '{{.ServerVersion}}' >/dev/null 2>&1
}

container_state() {
    local found
    found="$(timeout 10 docker ps -a --filter "name=^/$1$" --format '{{.Names}}')" || return 2
    if [[ -z "$found" ]]; then
        printf 'absent\n'
        return
    fi
    [[ "$found" == "$1" ]] || return 2
    timeout 10 docker inspect --format '{{.State.Status}}' "$1"
}

verify_ministack() {
    local actual expected
    actual="$(timeout 10 docker inspect --format '{{.Id}}' "$MINISTACK")" || return 1
    expected="$(compose ps -a -q ministack)" || return 1
    [[ -n "$expected" && "$actual" == "$expected"* ]] || return 1
    local mounts
    mounts="$(timeout 10 docker inspect --format '{{range .Mounts}}{{println .Name}}{{end}}' "$MINISTACK")" || return 1
    grep -Fxq pulumi-lab-ministack-state <<< "$mounts" || return 1
    grep -Fxq pulumi-lab-ministack-s3 <<< "$mounts" || return 1
    local binding
    binding="$(timeout 10 docker inspect --format '{{range index .HostConfig.PortBindings "4566/tcp"}}{{println .HostIp .HostPort}}{{end}}' "$MINISTACK")" || return 1
    [[ "$binding" == '127.0.0.1 4567' ]]
}

guard_ministack_transition() {
    local state mini_id="" children volumes
    [[ "$(container_state "$LEGACY_K3S")" == absent ]] ||
        die "INC-002: a transição do MiniStack pode remover o K3s legado e seus volumes."
    state="$(container_state "$MINISTACK")"
    if [[ "$state" != absent ]]; then
        verify_ministack || die "Identidade do MiniStack não confirmada."
        mini_id="$(timeout 10 docker inspect --format '{{.Id}}' "$MINISTACK")"
    fi
    children="$(timeout 10 docker ps -a --filter label=ministack --format '{{.Label "ministack.instance"}}' |
        awk -v owner="${mini_id:0:12}:4566" '$0=="" || $0=="<no value>" || $0==owner {print "encontrado"}')"
    volumes="$(timeout 10 docker volume ls --filter label=ministack --format '{{.Name}}')"
    if [[ -n "$mini_id" ]]; then
        volumes+="$(timeout 10 docker volume ls --filter "label=ministack.instance=${mini_id:0:12}:4566" --format '{{.Name}}')"
    fi
    [[ -z "$children$volumes" ]] || die "A limpeza do MiniStack pode afetar contêineres ou volumes gerenciados."
}

verify_k3s() {
    local group node details network
    group="$(timeout 10 docker ps -a --filter "label=k3d.cluster=$K3D_CLUSTER" --format '{{.Names}}')" || return 1
    [[ "$group" == "$K3S" ]] || return 1
    node="$(timeout 10 docker inspect --format '{{index .Config.Labels "k3d.role"}}' "$K3S")" || return 1
    [[ "$node" == server ]] || return 1
    # The dollar-prefixed variables belong to the Docker Go template.
    # shellcheck disable=SC2016
    network="$(timeout 10 docker inspect --format '{{range $k, $v := .NetworkSettings.Networks}}{{println $k}}{{end}}' "$K3S")" || return 1
    [[ "$network" == "$LAB_NETWORK" ]] || return 1
    details="$(timeout 10 docker inspect --format '{{range .Mounts}}{{println .Name .Destination}}{{end}}' "$K3S")" || return 1
    grep -Fxq "$K3D_VOLUME /var/lib/rancher/k3s" <<< "$details"
}

local_api_port() {
    local ports
    verify_k3s || return 1
    ports="$(timeout 10 docker port "$K3S" 6443/tcp)" || return 1
    [[ "$ports" == "127.0.0.1:$K3D_PORT" ]] || return 1
    printf '%s\n' "$K3D_PORT"
}

kube() {
    timeout 150 kubectl --kubeconfig "$LAB_CONFIG" --request-timeout=10s "$@"
}

valid_kubeconfig() {
    local port server
    port="$(local_api_port)" || return 1
    [[ -r "$LAB_CONFIG" ]] || return 1
    [[ "$(kube config current-context)" == "k3d-$K3D_CLUSTER" ]] || return 1
    server="$(kube config view --minify -o 'jsonpath={.clusters[0].cluster.server}')" || return 1
    [[ "$server" == "https://127.0.0.1:$port" ]] || return 1
    [[ "$(kube get --raw=/readyz)" == ok ]]
}

refresh_kubeconfig() {
    local port temp
    port="$(local_api_port)" || return 1
    if valid_kubeconfig; then
        return 0
    fi
    mkdir -p "$(dirname "$LAB_CONFIG")" || return 1
    temp="$(mktemp "$(dirname "$LAB_CONFIG")/.pulumi-lab.XXXXXXXX")" || return 1
    if ! timeout 10 k3d kubeconfig get "$K3D_CLUSTER" > "$temp"; then
        rm -f -- "$temp"
        return 1
    fi
    if [[ "$(timeout 10 kubectl --kubeconfig "$temp" config view --minify -o 'jsonpath={.clusters[0].cluster.server}')" != "https://127.0.0.1:$port" ]]; then
        rm -f -- "$temp"
        return 1
    fi
    if ! chmod 600 "$temp" || ! mv -- "$temp" "$LAB_CONFIG"; then
        rm -f -- "$temp"
        return 1
    fi
    valid_kubeconfig
}

lock_lifecycle() {
    require flock
    umask 077
    mkdir -p "$LAB_STATE_DIR"
    exec 9>"$LAB_STATE_DIR/lock"
    flock -n 9 || die "Outra operação do laboratório está em andamento."
}

intent() {
    if [[ -f "$LAB_STATE" ]]; then
        head -n 1 "$LAB_STATE"
    else
        printf 'RUNNING\n'
    fi
}

saved_replicas() {
    [[ ! -f "$LAB_STATE" ]] || tail -n +2 "$LAB_STATE"
}

write_intent() {
    local mode="$1" snapshot="${2:-}" temp
    temp="$(mktemp "$LAB_STATE_DIR/state.XXXXXXXX")"
    {
        printf '%s\n' "$mode"
        [[ -z "$snapshot" ]] || printf '%s\n' "$snapshot"
    } > "$temp"
    mv -- "$temp" "$LAB_STATE"
}

workloads() {
    # Namespace dedicado e namespace legado do Pulumi Lab, sem componentes kube-system.
    kube get deployments,statefulsets -A --no-headers \
        -o custom-columns='NS:.metadata.namespace,KIND:.kind,NAME:.metadata.name,DESIRED:.spec.replicas,READY:.status.readyReplicas,CURRENT:.status.replicas' |
        awk '($1=="helm-lab" || $1=="lab") {
            if ($5=="<none>") $5=0; if ($6=="<none>") $6=0;
            printf "%s\t%s\t%s\t%s\t%s\t%s\n",$1,tolower($2),$3,$4,$5,$6
        }'
}

validate_snapshot() {
    local namespace kind name replicas
    while IFS=$'\t' read -r namespace kind name replicas; do
        [[ -n "$namespace" ]] || continue
        [[ "$namespace" == helm-lab || "$namespace" == lab ]] || return 1
        [[ "$kind" == deployment || "$kind" == statefulset ]] || return 1
        [[ "$name" =~ ^[a-z0-9]([-a-z0-9.]*[a-z0-9])?$ && "$replicas" =~ ^[0-9]+$ ]] || return 1
    done <<< "$1"
}

scale_snapshot() {
    local snapshot="$1" mode="$2" namespace kind name replicas
    validate_snapshot "$snapshot" || die "Registro local de réplicas inválido."
    while IFS=$'\t' read -r namespace kind name replicas; do
        [[ -n "$namespace" ]] || continue
        [[ "$mode" != zero ]] || replicas=0
        log "Escala $namespace/$kind/$name para $replicas."
        kube -n "$namespace" scale "$kind/$name" --replicas="$replicas"
        kube -n "$namespace" rollout status "$kind/$name" --timeout=120s
    done <<< "$snapshot"
}

all_zero() {
    awk -F '\t' 'NF {count++; if ($4!=0 || $5!=0 || $6!=0) bad=1} END {exit !(count && !bad)}' <<< "$1"
}

all_ready() {
    awk -F '\t' 'NF {count++; if ($4!=$5 || $4!=$6) bad=1; total+=$4} END {exit !(count && total && !bad)}' <<< "$1"
}

check_autoscaling() {
    local targets
    targets="$(kube get hpa -A --no-headers -o custom-columns='NS:.metadata.namespace,NAME:.metadata.name')" || return 1
    if awk '$1=="helm-lab" || $1=="lab" {found=1} END {exit !found}' <<< "$targets"; then
        log "HPA encontrado nos namespaces do laboratório. A escala manual pode ser revertida pelo autoscaler."
        return 1
    fi
}

stop_port_forwards() {
    local proc pid exe arg candidate="" context="" explicit_context="" override="" i forward
    local -a args
    context="$(kube config current-context)" || return 1
    for proc in /proc/[0-9]*; do
        [[ -O "$proc" && -r "$proc/cmdline" ]] || continue
        exe="$(readlink "$proc/exe" 2>/dev/null)" || continue
        [[ "${exe##*/}" == kubectl ]] || continue
        mapfile -d '' -t args < "$proc/cmdline" 2>/dev/null || continue
        candidate=""; explicit_context=""; override=""; pid="${proc##*/}"
        forward=false
        for ((i=1; i<${#args[@]}; i++)); do
            arg="${args[i]}"
            case "$arg" in
                port-forward) forward=true ;;
                --kubeconfig=*) candidate="${arg#*=}" ;;
                --kubeconfig) candidate="${args[i+1]:-}"; ((i+=1)) ;;
                --context=*) explicit_context="${arg#*=}" ;;
                --context) explicit_context="${args[i+1]:-}"; ((i+=1)) ;;
                --server|--server=*|-s*) override=true ;;
            esac
        done
        [[ "$forward" == true && -z "$override" ]] || continue
        [[ -z "$explicit_context" || "$explicit_context" == "$context" ]] || continue
        if [[ -z "$candidate" && -r "$proc/environ" ]]; then
            while IFS= read -r -d '' arg; do
                if [[ "$arg" == KUBECONFIG=* ]]; then candidate="${arg#*=}"; break; fi
            done < "$proc/environ" 2>/dev/null || true
        fi
        [[ -n "$candidate" ]] || continue
        if [[ "$candidate" != /* ]]; then
            candidate="$(readlink -f "$proc/cwd/$candidate" 2>/dev/null)" || continue
        fi
        [[ "$candidate" == "$LAB_CONFIG" ]] || continue
        if kill -TERM "$pid" 2>/dev/null; then
            log "Port-forward do Pulumi Lab encerrado (PID $pid)."
        fi
    done
}

resources() {
    local label="$1" total1 idle1 total2 idle2 cpu
    local -a running=()
    log "Consumo de recursos $label"
    read -r total1 idle1 < <(awk '/^cpu / {for(i=2;i<=9;i++) t+=$i; print t,$5+$6; exit}' /proc/stat)
    sleep 1
    read -r total2 idle2 < <(awk '/^cpu / {for(i=2;i<=9;i++) t+=$i; print t,$5+$6; exit}' /proc/stat)
    cpu="$(awk -v t1="$total1" -v i1="$idle1" -v t2="$total2" -v i2="$idle2" 'BEGIN {if(t2>t1) printf "%.1f",100*(1-(i2-i1)/(t2-t1)); else print "N/D"}')"
    printf 'CPU host WSL: %s%%\n' "$cpu"
    free -m
    if [[ "$(container_state "$MINISTACK")" == running ]]; then running+=("$MINISTACK"); fi
    if [[ "$(container_state "$K3S")" == running ]]; then running+=("$K3S"); fi
    if (("${#running[@]}")); then
        timeout 15 docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}' "${running[@]}" || log "Métricas Docker indisponíveis."
    else
        printf 'Nenhum contêiner do laboratório em execução.\n'
    fi
}

ensure_image() {
    local images
    verify_k3s || die "Não foi possível confirmar a identidade do K3s."
    images="$(timeout 15 docker exec "$K3S" ctr --namespace k8s.io images ls -q)"
    if grep -Fxq "docker.io/library/$LAB_IMAGE" <<< "$images"; then
        if [[ "${1:-}" == --scan ]]; then scan_application; fi
        log "Imagem $LAB_IMAGE já disponível no containerd."
        return
    fi
    require trivy
    if ! timeout 10 docker image inspect "$LAB_IMAGE" >/dev/null 2>&1; then
        log "Construindo a imagem local."
        timeout 300 docker build -t "$LAB_IMAGE" docker/nginx
    fi
    scan_application
    require k3d
    timeout 180 k3d image import --cluster "$K3D_CLUSTER" "$LAB_IMAGE"
}

scan_application() {
    require trivy
    timeout 180 trivy image --scanners vuln --severity HIGH,CRITICAL --exit-code 1 "$LAB_IMAGE"
    timeout 180 trivy config --severity HIGH,CRITICAL --exit-code 1 helm/nginx
}

smoke_test() {
    local output pid port="" _attempt result=1 response
    output="$(mktemp)"
    kubectl --kubeconfig "$LAB_CONFIG" -n helm-lab port-forward --address 127.0.0.1 svc/lab-web-nginx :80 > "$output" 2>&1 &
    pid=$!
    for _attempt in {1..20}; do
        port="$(awk '/Forwarding from 127[.]0[.]0[.]1:/ {split($3,a,":"); print a[2]; exit}' "$output")"
        if [[ "$port" =~ ^[0-9]+$ ]]; then
            if response="$(curl --noproxy '*' --fail --silent --show-error --max-time 5 -w '\n%{http_code}' "http://127.0.0.1:$port/")" &&
                [[ "${response##*$'\n'}" == 200 && "${response,,}" == *nginx* ]]; then
                result=0
                log "Smoke test HTTP 200 NGINX aprovado."
                break
            fi
        fi
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
    done
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    rm -f -- "$output"
    return "$result"
}

wait_until() {
    local message="$1" attempt
    shift
    for attempt in {1..30}; do
        if "$@"; then return 0; fi
        if [[ "$attempt" != 30 ]]; then sleep 2; fi
    done
    die "$message"
}

workloads_scaled_down() {
    local current
    current="$(workloads)" && all_zero "$current"
}

mini_ready() {
    curl --noproxy '*' --fail --silent --max-time 2 "$AWS_ENDPOINT_URL/" >/dev/null
}

aws_simulated() {
    local python="$LAB_ROOT/.venv/bin/python"
    [[ -x "$python" ]] || die "Crie .venv e instale requirements.txt."
    timeout 30 "$python" - <<'PYTHON'
import json
from scripts.health import Settings, aws_inventory, eks_status

settings = Settings.from_env()
inventory = aws_inventory(settings)
print(json.dumps({"aws_simulado": inventory, "eks_simulado": eks_status(settings)}))
raise SystemExit(not inventory["ok"])
PYTHON
}

lab_helm() {
    timeout 330 helm --kubeconfig "$LAB_CONFIG" --namespace helm-lab "$@"
}

deploy_application() {
    timeout 30 helm lint helm/nginx
    ensure_image --scan
    lab_helm upgrade --install lab-web helm/nginx --create-namespace --atomic --wait --timeout 5m
    kube -n helm-lab rollout status deployment/lab-web-nginx --timeout=120s
}

parse_profile() {
    local operation="$1"
    shift
    LAB_PROFILE=full
    case "$#" in
        0) ;;
        1)
            [[ "$operation" == stop && "$1" == --soft ]] || die "Use --help para consultar os argumentos."
            LAB_PROFILE=app
            ;;
        2)
            [[ "$1" == --profile ]] || die "Argumento esperado: --profile."
            LAB_PROFILE="$2"
            ;;
        *) die "Use --help para consultar os argumentos." ;;
    esac
    case "$LAB_PROFILE" in
        core|app|gitops|full) ;;
        *) die "Perfil indisponível: $LAB_PROFILE. Use core, app, gitops ou full." ;;
    esac
}

ministack_address() {
    local address
    verify_ministack || return 1
    address="$(timeout 10 docker inspect --format '{{(index .NetworkSettings.Networks "pulumi-lab-network").IPAddress}}' "$MINISTACK")" || return 1
    [[ "$address" =~ ^([0-9]{1,3}[.]){3}[0-9]{1,3}$ ]] || return 1
    printf '%s\n' "$address"
}

reconcile_ministack_service() {
    local address
    address="$(ministack_address)" || die "MiniStack indisponível na rede $LAB_NETWORK."
    kube apply -f - <<YAML
apiVersion: v1
kind: Namespace
metadata:
  name: pulumi-lab-system
---
apiVersion: v1
kind: Service
metadata:
  name: ministack
  namespace: pulumi-lab-system
spec:
  ports:
    - name: http
      port: 4566
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: ministack
  namespace: pulumi-lab-system
  labels:
    kubernetes.io/service-name: ministack
addressType: IPv4
ports:
  - name: http
    port: 4566
endpoints:
  - addresses: ["$address"]
    conditions:
      ready: true
YAML
}

ministack_service_ready() {
    local address service endpoints
    address="$(ministack_address)" || return 1
    service="$(kube -n pulumi-lab-system get svc ministack -o 'jsonpath={.spec.type}/{.spec.ports[0].port}')" || return 1
    endpoints="$(kube -n pulumi-lab-system get endpointslice ministack -o 'jsonpath={.endpoints[0].addresses[0]}')" || return 1
    [[ "$service" == ClusterIP/4566 && "$endpoints" == "$address" ]]
}

ministack_from_app() {
    local response endpoint=http://ministack.pulumi-lab-system.svc.cluster.local:4566
    kube -n helm-lab exec deployment/lab-web-nginx -- wget -Y off -q -T 5 -O /dev/null "$endpoint/" || return 1
    response="$(kube -n helm-lab exec deployment/lab-web-nginx -- wget -Y off -q -T 5 -O - "$endpoint/?Action=DescribeVpcs&Version=2016-11-15")" || return 1
    [[ "$response" == *DescribeVpcsResponse* ]] || return 1
    log "DNS interno, HTTP e EC2 DescribeVpcs via NGINX: OK."
}
