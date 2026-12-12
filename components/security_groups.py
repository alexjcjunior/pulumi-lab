import pulumi_aws as aws

from components.vpc import tags, vpc

eks_security_group = aws.ec2.SecurityGroup(
    "eks-security-group",
    vpc_id=vpc.id,
    description="Additional EKS security group",
    tags=tags("pulumi-eks-sg"),
)
eks_https_ingress = aws.vpc.SecurityGroupIngressRule(
    "eks-https-ingress",
    security_group_id=eks_security_group.id,
    cidr_ipv4=vpc.cidr_block,
    ip_protocol="tcp",
    from_port=443,
    to_port=443,
)
eks_egress = aws.vpc.SecurityGroupEgressRule(
    "eks-egress", security_group_id=eks_security_group.id, cidr_ipv4="0.0.0.0/0", ip_protocol="-1"
)
