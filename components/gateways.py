import pulumi_aws as aws

from components.vpc import tags, vpc

internet_gateway = aws.ec2.InternetGateway("lab-igw", vpc_id=vpc.id, tags=tags("pulumi-lab-igw"))
