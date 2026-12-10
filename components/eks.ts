import * as aws from "@pulumi/aws";

import {
    clusterRole,
    clusterPolicy
} from "./iam";

import { privateSubnets } from "./subnets";
import { eksSecurityGroup } from "./security-groups";
import { privateRoutes } from "./private-routes";

export const eksCluster = new aws.eks.Cluster(
    "lab-eks", {
        name: "pulumi-lab-eks",

        roleArn: clusterRole.arn,

        vpcConfig: {
            subnetIds: privateSubnets.map(
                subnet => subnet.id
            ),

            securityGroupIds: [
                eksSecurityGroup.id
            ],

            endpointPrivateAccess: true,
            endpointPublicAccess: true
        },

        tags: {
            Name: "pulumi-lab-eks",
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }, {
        deleteBeforeReplace: true,
        dependsOn: [
            clusterPolicy,
            ...privateRoutes
        ]
    }
);
