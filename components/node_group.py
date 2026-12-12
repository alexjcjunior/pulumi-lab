import pulumi
import pulumi_aws as aws

from components.eks import eks_cluster
from components.iam import node_policy_attachments, node_role
from components.private_routes import private_associations, private_routes
from components.subnets import private_subnets
from components.vpc import tags

node_group = aws.eks.NodeGroup(
    "lab-workers",
    cluster_name=eks_cluster.name,
    node_group_name="pulumi-lab-workers",
    node_role_arn=node_role.arn,
    subnet_ids=[subnet.id for subnet in private_subnets],
    instance_types=["t3.medium"],
    capacity_type="ON_DEMAND",
    scaling_config=aws.eks.NodeGroupScalingConfigArgs(desired_size=2, min_size=1, max_size=3),
    tags=tags("pulumi-lab-workers"),
    opts=pulumi.ResourceOptions(
        delete_before_replace=True,
        depends_on=[eks_cluster, *node_policy_attachments, *private_routes, *private_associations],
    ),
)
