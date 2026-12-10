import * as aws from "@pulumi/aws";
import { vpc } from "./vpc";
import { internetGateway } from "./gateways";
import { publicSubnets } from "./subnets";

export const publicRouteTable = new aws.ec2.RouteTable(
    "public-route-table", {
        vpcId: vpc.id,
        tags: {
            Name: "pulumi-public-rt",
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }
);

export const publicRoute = new aws.ec2.Route(
    "public-internet-route", {
        routeTableId: publicRouteTable.id,
        destinationCidrBlock: "0.0.0.0/0",
        gatewayId: internetGateway.id
    }
);

export const publicAssociations = publicSubnets.map(
    (subnet, index) =>
        new aws.ec2.RouteTableAssociation(
            `public-association-${index + 1}`, {
                subnetId: subnet.id,
                routeTableId: publicRouteTable.id
            }
        )
);
