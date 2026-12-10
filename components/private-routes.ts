import * as aws from "@pulumi/aws";
import { vpc } from "./vpc";
import { privateSubnets } from "./subnets";
import { natGateways } from "./nat";

export const privateRouteTables = privateSubnets.map(
    (_, index) =>
        new aws.ec2.RouteTable(
            `private-route-table-${index + 1}`, {
                vpcId: vpc.id,
                tags: {
                    Name: `pulumi-private-rt-${index + 1}`,
                    Environment: "dev",
                    ManagedBy: "Pulumi"
                }
            }
        )
);

export const privateRoutes = privateRouteTables.map(
    (routeTable, index) =>
        new aws.ec2.Route(
            `private-nat-route-${index + 1}`, {
                routeTableId: routeTable.id,
                destinationCidrBlock: "0.0.0.0/0",
                natGatewayId: natGateways[index].id
            }
        )
);

export const privateAssociations = privateSubnets.map(
    (subnet, index) =>
        new aws.ec2.RouteTableAssociation(
            `private-association-${index + 1}`, {
                subnetId: subnet.id,
                routeTableId: privateRouteTables[index].id
            }
        )
);