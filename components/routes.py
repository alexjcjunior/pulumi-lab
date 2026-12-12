import pulumi_aws as aws

from components.gateways import internet_gateway
from components.subnets import public_subnets
from components.vpc import tags, vpc

public_route_table = aws.ec2.RouteTable(
    "public-route-table", vpc_id=vpc.id, tags=tags("pulumi-public-rt")
)
public_route = aws.ec2.Route(
    "public-internet-route",
    route_table_id=public_route_table.id,
    destination_cidr_block="0.0.0.0/0",
    gateway_id=internet_gateway.id,
)
public_associations = [
    aws.ec2.RouteTableAssociation(
        f"public-association-{i}", subnet_id=subnet.id, route_table_id=public_route_table.id
    )
    for i, subnet in enumerate(public_subnets, 1)
]
