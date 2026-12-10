import { vpc } from "./components/vpc";
import { eksCluster } from "./components/eks";
import { nodeGroup } from "./components/node-group";

import {
    publicSubnets,
    privateSubnets
} from "./components/subnets";

import {
    internetGateway
} from "./components/gateways";

import {
    publicRouteTable,
    publicRoute,
    publicAssociations
} from "./components/routes";

import {
    elasticIps,
    natGateways
} from "./components/nat";

import {
    privateRouteTables,
    privateRoutes,
    privateAssociations
} from "./components/private-routes";

// VPC
export const vpcId = vpc.id;
export const vpcCidr = vpc.cidrBlock;

// Subnets
export const publicSubnetIds =
    publicSubnets.map(subnet => subnet.id);

export const privateSubnetIds =
    privateSubnets.map(subnet => subnet.id);

// Internet Gateway
export const internetGatewayId = internetGateway.id;

// Public Routing
export const publicRouteTableId = publicRouteTable.id;
export const publicRouteId = publicRoute.id;

export const publicAssociationIds =
    publicAssociations.map(association => association.id);

// NAT Gateways
export const elasticIpIds =
    elasticIps.map(eip => eip.id);

export const natGatewayIds =
    natGateways.map(nat => nat.id);

// Private Routing
export const privateRouteTableIds =
    privateRouteTables.map(rt => rt.id);

export const privateRouteIds =
    privateRoutes.map(route => route.id);

export const privateAssociationIds =
    privateAssociations.map(association => association.id);

import {
    eksSecurityGroup,
    eksHttpsIngress,
    eksEgress
} from "./components/security-groups";

export const eksSecurityGroupId =
    eksSecurityGroup.id;

export const eksIngressRuleId =
    eksHttpsIngress.id;

export const eksEgressRuleId =
    eksEgress.id;

import {
    clusterRole,
    clusterPolicy,
    nodeRole,
    nodePolicyAttachments
} from "./components/iam";

export const clusterRoleArn = clusterRole.arn;
export const clusterPolicyId = clusterPolicy.id;

export const nodeRoleArn = nodeRole.arn;

export const nodePolicyIds =
    nodePolicyAttachments.map(policy => policy.id);

export const eksClusterName = eksCluster.name;
export const eksClusterArn = eksCluster.arn;
export const eksClusterEndpoint = eksCluster.endpoint;
export const eksClusterVersion = eksCluster.version;

export const nodeGroupName =
    nodeGroup.nodeGroupName;

export const nodeGroupArn =
    nodeGroup.arn;

export const nodeGroupStatus =
    nodeGroup.status;