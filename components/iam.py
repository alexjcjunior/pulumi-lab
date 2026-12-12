import json

import pulumi_aws as aws


def role(name: str, service: str) -> aws.iam.Role:
    return aws.iam.Role(
        name,
        name=f"pulumi-{name}",
        assume_role_policy=json.dumps(
            {
                "Version": "2012-10-17",
                "Statement": [
                    {
                        "Effect": "Allow",
                        "Principal": {"Service": service},
                        "Action": "sts:AssumeRole",
                    }
                ],
            },
            separators=(",", ":"),
        ),
        tags={"Environment": "dev", "ManagedBy": "Pulumi"},
    )


cluster_role = role("eks-cluster-role", "eks.amazonaws.com")
cluster_policy = aws.iam.RolePolicyAttachment(
    "eks-cluster-policy",
    role=cluster_role.name,
    policy_arn="arn:aws:iam::aws:policy/AmazonEKSClusterPolicy",
)
node_role = role("eks-node-role", "ec2.amazonaws.com")
node_policy_attachments = [
    aws.iam.RolePolicyAttachment(
        f"node-{policy}",
        role=node_role.name,
        policy_arn=f"arn:aws:iam::aws:policy/{policy}",
    )
    for policy in (
        "AmazonEKSWorkerNodePolicy",
        "AmazonEC2ContainerRegistryPullOnly",
        "AmazonEKS_CNI_Policy",
    )
]
