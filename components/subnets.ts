import * as aws from "@pulumi/aws";
import { vpc } from "./vpc";

const zones = ["us-east-1a", "us-east-1b"];

export const publicSubnets = zones.map((zone, index) =>
    new aws.ec2.Subnet(`public-subnet-${index + 1}`, {
        vpcId: vpc.id,
        cidrBlock: `10.0.${index + 1}.0/24`,
        availabilityZone: zone,
        mapPublicIpOnLaunch: true,

        tags: {
            Name: `pulumi-public-${index + 1}`,
            Environment: "dev",
            ManagedBy: "Pulumi",
            "kubernetes.io/role/elb": "1"
        }
    })
);

export const privateSubnets = zones.map((zone, index) =>
    new aws.ec2.Subnet(`private-subnet-${index + 1}`, {
        vpcId: vpc.id,
        cidrBlock: `10.0.${index + 11}.0/24`,
        availabilityZone: zone,
        mapPublicIpOnLaunch: false,

        tags: {
            Name: `pulumi-private-${index + 1}`,
            Environment: "dev",
            ManagedBy: "Pulumi",
            "kubernetes.io/role/internal-elb": "1"
        }
    })
);
