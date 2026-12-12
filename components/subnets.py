import pulumi_aws as aws

from components.vpc import tags, vpc


def subnets(access: str, offset: int, public: bool, role: str) -> list[aws.ec2.Subnet]:
    return [
        aws.ec2.Subnet(
            f"{access}-subnet-{i}",
            vpc_id=vpc.id,
            cidr_block=f"10.0.{offset + i}.0/24",
            availability_zone=zone,
            map_public_ip_on_launch=public,
            tags={**tags(f"pulumi-{access}-{i}"), f"kubernetes.io/role/{role}": "1"},
        )
        for i, zone in enumerate(("us-east-1a", "us-east-1b"), 1)
    ]


public_subnets = subnets("public", 0, True, "elb")
private_subnets = subnets("private", 10, False, "internal-elb")
