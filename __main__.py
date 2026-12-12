import pulumi

from components.eks import eks_cluster
from components.gateways import internet_gateway
from components.iam import cluster_policy, cluster_role, node_policy_attachments, node_role
from components.nat import elastic_ips, nat_gateways
from components.node_group import node_group
from components.private_routes import private_associations, private_route_tables, private_routes
from components.routes import public_associations, public_route, public_route_table
from components.security_groups import eks_egress, eks_https_ingress, eks_security_group
from components.subnets import private_subnets, public_subnets
from components.vpc import vpc

for name, value in {
    "vpcId": vpc.id,
    "vpcCidr": vpc.cidr_block,
    "publicSubnetIds": [subnet.id for subnet in public_subnets],
    "privateSubnetIds": [subnet.id for subnet in private_subnets],
    "internetGatewayId": internet_gateway.id,
    "publicRouteTableId": public_route_table.id,
    "publicRouteId": public_route.id,
    "publicAssociationIds": [item.id for item in public_associations],
    "elasticIpIds": [item.id for item in elastic_ips],
    "natGatewayIds": [item.id for item in nat_gateways],
    "privateRouteTableIds": [item.id for item in private_route_tables],
    "privateRouteIds": [item.id for item in private_routes],
    "privateAssociationIds": [item.id for item in private_associations],
    "eksSecurityGroupId": eks_security_group.id,
    "eksIngressRuleId": eks_https_ingress.id,
    "eksEgressRuleId": eks_egress.id,
    "clusterRoleArn": cluster_role.arn,
    "clusterPolicyId": cluster_policy.id,
    "nodeRoleArn": node_role.arn,
    "nodePolicyIds": [item.id for item in node_policy_attachments],
    "eksClusterName": eks_cluster.name,
    "eksClusterArn": eks_cluster.arn,
    "eksClusterEndpoint": eks_cluster.endpoint,
    "eksClusterVersion": eks_cluster.version,
    "nodeGroupName": node_group.node_group_name,
    "nodeGroupArn": node_group.arn,
    "nodeGroupStatus": node_group.status,
}.items():
    pulumi.export(name, value)
