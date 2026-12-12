import pulumi_aws as aws

from components.nat import nat_gateways
from components.subnets import private_subnets
from components.vpc import tags, vpc

private_route_tables = [
    aws.ec2.RouteTable(
        f"private-route-table-{i}", vpc_id=vpc.id, tags=tags(f"pulumi-private-rt-{i}")
    )
    for i in range(1, len(private_subnets) + 1)
]
private_routes = [
    aws.ec2.Route(
        f"private-nat-route-{i}",
        route_table_id=table.id,
        destination_cidr_block="0.0.0.0/0",
        nat_gateway_id=nat.id,
    )
    for i, (table, nat) in enumerate(zip(private_route_tables, nat_gateways, strict=True), 1)
]
private_associations = [
    aws.ec2.RouteTableAssociation(
        f"private-association-{i}", subnet_id=subnet.id, route_table_id=table.id
    )
    for i, (subnet, table) in enumerate(zip(private_subnets, private_route_tables, strict=True), 1)
]
