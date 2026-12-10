import * as aws from "@pulumi/aws";
import { publicSubnets } from "./subnets";
import { internetGateway } from "./gateways";

export const elasticIps = publicSubnets.map(
    (_, index) =>
        new aws.ec2.Eip(`nat-eip-${index + 1}`, {
            domain: "vpc",
            tags: {
                Name: `pulumi-nat-eip-${index + 1}`,
                Environment: "dev",
                ManagedBy: "Pulumi"
            }
        })
);

export const natGateways = publicSubnets.map(
    (subnet, index) =>
        new aws.ec2.NatGateway(`nat-gateway-${index + 1}`, {
            allocationId: elasticIps[index].id,
            subnetId: subnet.id,
            connectivityType: "public",
            tags: {
                Name: `pulumi-nat-${index + 1}`,
                Environment: "dev",
                ManagedBy: "Pulumi"
            }
        }, {
            dependsOn: [internetGateway]
        })
);
