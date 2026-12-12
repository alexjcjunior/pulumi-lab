"""Diagnóstico local. As mensagens do relatório omitem URLs e exceções brutas."""

import argparse
import http.client
import ipaddress
import json
import logging
import os
import socket
import subprocess
from dataclasses import dataclass
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

LOG = logging.getLogger(__name__)


def local_url(value: str) -> str:
    if any(ord(char) < 33 or ord(char) == 127 for char in value):
        raise ValueError("O endpoint deve ser HTTP(S) em loopback.")
    parsed = urlsplit(value)
    host = parsed.hostname
    port = parsed.port
    if (
        parsed.scheme not in {"http", "https"}
        or parsed.username is not None
        or parsed.password is not None
        or parsed.fragment
        or host is None
        or port == 0
    ):
        raise ValueError("O endpoint deve ser HTTP(S) em loopback.")
    if host == "localhost":
        return parsed._replace(netloc=f"127.0.0.1:{port}" if port else "127.0.0.1").geturl()
    try:
        if ipaddress.ip_address(host).is_loopback:
            return value
    except ValueError:
        pass
    raise ValueError("O endpoint deve ser HTTP(S) em loopback.")


@dataclass(frozen=True)
class Settings:
    endpoint: str
    region: str
    cluster: str
    timeout: int
    application_url: str | None

    @classmethod
    def from_env(cls) -> "Settings":
        endpoint = local_url(os.getenv("AWS_ENDPOINT_URL", "http://127.0.0.1:4567"))
        if urlsplit(endpoint).path not in {"", "/"} or urlsplit(endpoint).query:
            raise ValueError("O endpoint AWS deve apontar para a raiz do MiniStack.")
        timeout = int(os.getenv("LAB_TIMEOUT", "5"))
        if not 1 <= timeout <= 60:
            raise ValueError("LAB_TIMEOUT deve estar entre 1 e 60 segundos.")
        application = os.getenv("LAB_HTTP_URL")
        return cls(
            endpoint=endpoint,
            region=os.getenv("AWS_DEFAULT_REGION", "us-east-1"),
            cluster=os.getenv("LAB_EKS_CLUSTER", "pulumi-lab-eks"),
            timeout=timeout,
            application_url=local_url(application) if application else None,
        )


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def http_check(url: str, timeout: int, *, any_status: bool = False) -> dict[str, Any]:
    opener = build_opener(ProxyHandler({}), NoRedirect())
    try:
        with opener.open(Request(local_url(url)), timeout=timeout) as response:
            return {"ok": 200 <= response.status < 300, "status": response.status}
    except HTTPError as exc:
        exc.close()
        return {"ok": any_status, "status": exc.code}
    except (TimeoutError, URLError, OSError, http.client.HTTPException):
        return {"ok": False, "reason": "http_unavailable"}


def aws_client(service: str, settings: Settings) -> Any:
    return boto3.client(
        service,
        endpoint_url=local_url(settings.endpoint),
        region_name=settings.region,
        aws_access_key_id="test",
        aws_secret_access_key="test",
        config=Config(
            connect_timeout=settings.timeout,
            read_timeout=settings.timeout,
            retries={"total_max_attempts": 1},
            proxies={},
        ),
    )


def aws_inventory(settings: Settings) -> dict[str, Any]:
    try:
        vpcs = aws_client("ec2", settings).describe_vpcs()["Vpcs"]
        if not isinstance(vpcs, list):
            raise TypeError
        return {"ok": True, "vpc_count": len(vpcs)}
    except (BotoCoreError, ClientError) as exc:
        return {"ok": False, "reason": type(exc).__name__}
    except (KeyError, TypeError):
        return {"ok": False, "reason": "unexpected_response"}


def eks_status(settings: Settings) -> dict[str, Any]:
    try:
        status = aws_client("eks", settings).describe_cluster(name=settings.cluster)["cluster"][
            "status"
        ]
        if status not in {"CREATING", "ACTIVE", "DELETING", "FAILED", "UPDATING", "PENDING"}:
            raise ValueError
        return {"ok": status == "ACTIVE", "status": status}
    except ClientError as exc:
        if exc.response.get("Error", {}).get("Code") == "ResourceNotFoundException":
            return {"ok": False, "status": "NOT_FOUND"}
        return {"ok": False, "reason": "ClientError"}
    except BotoCoreError as exc:
        return {"ok": False, "reason": type(exc).__name__}
    except (KeyError, TypeError, ValueError):
        return {"ok": False, "reason": "unexpected_response"}


def kubernetes_ready(settings: Settings) -> dict[str, Any]:
    try:
        names = subprocess.run(
            ["docker", "ps", "--filter", "name=^/ministack-eks-", "--format", "{{.Names}}"],
            capture_output=True,
            text=True,
            check=True,
            timeout=settings.timeout,
        ).stdout.splitlines()
        matching = [
            name
            for name in names
            if name.startswith("ministack-eks-")
            and name.endswith(f"-{settings.region}-{settings.cluster}")
        ]
        if len(matching) != 1:
            return {"ok": False, "reason": "expected_one_k3s_container"}
        published = subprocess.run(
            ["docker", "port", matching[0], "6443/tcp"],
            capture_output=True,
            text=True,
            check=True,
            timeout=settings.timeout,
        ).stdout.splitlines()
        ports = [
            line.removeprefix("127.0.0.1:") for line in published if line.startswith("127.0.0.1:")
        ]
        if len(ports) != 1 or not ports[0].isdigit() or not 1 <= int(ports[0]) <= 65535:
            return {"ok": False, "reason": "k3s_loopback_port_missing"}
        with socket.create_connection(("127.0.0.1", int(ports[0])), timeout=settings.timeout):
            pass
        result = subprocess.run(
            [
                "docker",
                "exec",
                matching[0],
                "kubectl",
                "--kubeconfig",
                "/etc/rancher/k3s/k3s.yaml",
                f"--request-timeout={settings.timeout}s",
                "get",
                "--raw=/readyz",
            ],
            capture_output=True,
            text=True,
            check=True,
            timeout=settings.timeout + 2,
        )
        return {"ok": result.stdout.strip() == "ok"}
    except (OSError, subprocess.SubprocessError) as exc:
        return {"ok": False, "reason": type(exc).__name__}


def health_report(settings: Settings, *, allow_missing: bool = False) -> dict[str, Any]:
    endpoint = http_check(settings.endpoint, settings.timeout, any_status=True)
    inventory = aws_inventory(settings)
    eks = eks_status(settings)
    kubernetes = kubernetes_ready(settings)
    app = (
        http_check(settings.application_url, settings.timeout) if settings.application_url else None
    )
    healthy_cluster = eks["ok"] and kubernetes["ok"]
    missing_cluster = allow_missing and eks.get("status") == "NOT_FOUND"
    return {
        "ok": endpoint["ok"]
        and inventory["ok"]
        and (healthy_cluster or missing_cluster)
        and (app is None or app["ok"]),
        "ministack_http": endpoint,
        "aws_inventory": inventory,
        "eks": eks,
        "kubernetes": kubernetes,
        "application": app,
        "eks_active_kubernetes_unavailable": eks["ok"] and not kubernetes["ok"],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--allow-missing-cluster", action="store_true")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
    try:
        report = health_report(Settings.from_env(), allow_missing=args.allow_missing_cluster)
    except ValueError:
        LOG.error("Configuracao invalida. Verifique endpoints locais e LAB_TIMEOUT.")
        return 2
    if report["eks_active_kubernetes_unavailable"]:
        LOG.warning("EKS ACTIVE com API Kubernetes indisponivel. Consulte INC-002.")
    print(json.dumps(report, indent=2))
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
