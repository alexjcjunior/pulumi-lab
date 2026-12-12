import pulumi
import pulumi_aws as aws

from components.iam import cluster_policy, cluster_role
from components.private_routes import private_routes
from components.security_groups import eks_security_group
from components.subnets import private_subnets
from components.vpc import tags

eks_cluster = aws.eks.Cluster(
    "lab-eks",
    name="pulumi-lab-eks",
    role_arn=cluster_role.arn,
    vpc_config=aws.eks.ClusterVpcConfigArgs(
        subnet_ids=[subnet.id for subnet in private_subnets],
        security_group_ids=[eks_security_group.id],
        endpoint_private_access=True,
        endpoint_public_access=True,
    ),
    tags=tags("pulumi-lab-eks"),
    opts=pulumi.ResourceOptions(
        delete_before_replace=True, depends_on=[cluster_policy, *private_routes]
    ),
)
