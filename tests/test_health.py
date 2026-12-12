import subprocess
from unittest.mock import Mock

import pytest
from botocore.exceptions import ClientError, EndpointConnectionError

from scripts import health


@pytest.fixture
def settings():
    return health.Settings("http://127.0.0.1:4567", "us-east-1", "pulumi-lab-eks", 5, None)


@pytest.mark.parametrize(
    "endpoint",
    [
        "https://eks.amazonaws.com",
        "http://127.0.0.1@aws.amazon.com",
        "http://other@127.0.0.1",
        "http://127.0.0.1:invalid",
        "ftp://127.0.0.1",
        "http://127.0.0.1\n:4567",
    ],
)
def test_rejects_nonlocal_and_invalid_endpoints(endpoint):
    with pytest.raises(ValueError):
        health.local_url(endpoint)


def test_settings_normalize_localhost_and_validate_timeout(monkeypatch):
    monkeypatch.setenv("AWS_ENDPOINT_URL", "http://localhost:4567")
    monkeypatch.setenv("LAB_TIMEOUT", "4")
    monkeypatch.setenv("LAB_HTTP_URL", "http://[::1]:8080/health")
    assert health.Settings.from_env().endpoint == "http://127.0.0.1:4567"
    assert health.Settings.from_env().timeout == 4
    monkeypatch.setenv("LAB_TIMEOUT", "0")
    with pytest.raises(ValueError):
        health.Settings.from_env()


def test_aws_client_forces_explicit_local_endpoint_and_mock_credentials(monkeypatch, settings):
    client = Mock()
    monkeypatch.setattr(health.boto3, "client", client)
    health.aws_client("eks", settings)
    _, kwargs = client.call_args
    assert kwargs["endpoint_url"] == settings.endpoint
    assert kwargs["aws_access_key_id"] == kwargs["aws_secret_access_key"] == "test"
    assert kwargs["config"].proxies == {}
    assert kwargs["config"].connect_timeout == 5


def test_eks_missing_and_unavailable(monkeypatch, settings):
    client = Mock()
    monkeypatch.setattr(health, "aws_client", lambda *_: client)
    client.describe_cluster.side_effect = ClientError(
        {"Error": {"Code": "ResourceNotFoundException"}}, "DescribeCluster"
    )
    assert health.eks_status(settings) == {"ok": False, "status": "NOT_FOUND"}
    client.describe_cluster.side_effect = EndpointConnectionError(endpoint_url=settings.endpoint)
    assert health.eks_status(settings) == {"ok": False, "reason": "EndpointConnectionError"}


def test_unexpected_aws_responses(monkeypatch, settings):
    client = Mock()
    client.describe_vpcs.return_value = {"Vpcs": {}}
    client.describe_cluster.return_value = {"cluster": {"status": "UNKNOWN"}}
    monkeypatch.setattr(health, "aws_client", lambda *_: client)
    assert health.aws_inventory(settings)["reason"] == "unexpected_response"
    assert health.eks_status(settings)["reason"] == "unexpected_response"


def test_http_timeout(monkeypatch, settings):
    opener = Mock()
    opener.open.side_effect = TimeoutError
    monkeypatch.setattr(health, "build_opener", lambda *_: opener)
    assert health.http_check(settings.endpoint, 5) == {"ok": False, "reason": "http_unavailable"}
    assert opener.open.call_args.kwargs["timeout"] == 5


def test_http_success(monkeypatch, settings):
    opener = Mock()
    opener.open.return_value = response = Mock()
    response.__enter__ = Mock(return_value=Mock(status=204))
    response.__exit__ = Mock(return_value=False)
    monkeypatch.setattr(health, "build_opener", lambda *_: opener)
    assert health.http_check(settings.endpoint, 5) == {"ok": True, "status": 204}


def test_docker_timeout(monkeypatch, settings):
    monkeypatch.setattr(
        health.subprocess, "run", Mock(side_effect=subprocess.TimeoutExpired(["docker"], 5))
    )
    assert health.kubernetes_ready(settings) == {"ok": False, "reason": "TimeoutExpired"}


def test_active_eks_without_kubernetes_never_passes(monkeypatch, settings):
    monkeypatch.setattr(health, "http_check", lambda *_, **__: {"ok": True})
    monkeypatch.setattr(health, "aws_inventory", lambda _: {"ok": True, "vpc_count": 1})
    monkeypatch.setattr(health, "eks_status", lambda _: {"ok": True, "status": "ACTIVE"})
    monkeypatch.setattr(health, "kubernetes_ready", lambda _: {"ok": False})
    report = health.health_report(settings, allow_missing=True)
    assert not report["ok"]
    assert report["eks_active_kubernetes_unavailable"]


def test_missing_eks_allowed_only_when_requested(monkeypatch, settings):
    monkeypatch.setattr(health, "http_check", lambda *_, **__: {"ok": True})
    monkeypatch.setattr(health, "aws_inventory", lambda _: {"ok": True})
    monkeypatch.setattr(health, "eks_status", lambda _: {"ok": False, "status": "NOT_FOUND"})
    monkeypatch.setattr(health, "kubernetes_ready", lambda _: {"ok": False})
    assert not health.health_report(settings)["ok"]
    assert health.health_report(settings, allow_missing=True)["ok"]


def test_docker_reports_k3s_without_a_published_local_port(monkeypatch, settings):
    monkeypatch.setattr(
        health.subprocess,
        "run",
        Mock(
            side_effect=[
                Mock(stdout="ministack-eks-000000000000-us-east-1-pulumi-lab-eks\n"),
                Mock(stdout=""),
            ]
        ),
    )
    assert health.kubernetes_ready(settings) == {"ok": False, "reason": "k3s_loopback_port_missing"}
