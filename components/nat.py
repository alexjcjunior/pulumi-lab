import pulumi
import pulumi_aws as aws

from components.gateways import internet_gateway
from components.subnets import public_subnets
from components.vpc import tags

elastic_ips = [
    aws.ec2.Eip(f"nat-eip-{i}", domain="vpc", tags=tags(f"pulumi-nat-eip-{i}"))
    for i in range(1, len(public_subnets) + 1)
]
nat_gateways = [
    aws.ec2.NatGateway(
        f"nat-gateway-{i}",
        allocation_id=eip.id,
        subnet_id=subnet.id,
        connectivity_type="public",
        tags=tags(f"pulumi-nat-gateway-{i}"),
        opts=pulumi.ResourceOptions(depends_on=[internet_gateway]),
    )
    for i, (subnet, eip) in enumerate(zip(public_subnets, elastic_ips, strict=True), 1)
]
