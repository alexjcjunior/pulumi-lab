import pulumi_aws as aws


def tags(name: str) -> dict[str, str]:
    return {"Name": name, "Environment": "dev", "ManagedBy": "Pulumi"}


vpc = aws.ec2.Vpc(
    "lab-vpc",
    cidr_block="10.0.0.0/16",
    enable_dns_support=True,
    enable_dns_hostnames=True,
    tags=tags("pulumi-lab-vpc"),
)
