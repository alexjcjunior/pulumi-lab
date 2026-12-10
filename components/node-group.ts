import * as aws from "@pulumi/aws";

import { eksCluster } from "./eks";
import { privateSubnets } from "./subnets";

import {
    nodeRole,
    nodePolicyAttachments
} from "./iam";

import {
    privateRoutes,
    privateAssociations
} from "./private-routes";

export const nodeGroup = new aws.eks.NodeGroup(
    "lab-workers", {
        clusterName: eksCluster.name,
        nodeGroupName: "pulumi-lab-workers",

        nodeRoleArn: nodeRole.arn,

        subnetIds: privateSubnets.map(
            subnet => subnet.id
        ),

        instanceTypes: ["t3.medium"],
        capacityType: "ON_DEMAND",

        scalingConfig: {
            desiredSize: 2,
            minSize: 1,
            maxSize: 3
        },

        tags: {
            Name: "pulumi-lab-workers",
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }, {
        deleteBeforeReplace: true,
        dependsOn: [
            eksCluster,
            ...nodePolicyAttachments,
            ...privateRoutes,
            ...privateAssociations
        ]
    }
);