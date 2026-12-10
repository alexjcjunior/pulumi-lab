import * as aws from "@pulumi/aws";
import { vpc } from "./vpc";

export const eksSecurityGroup = new aws.ec2.SecurityGroup(
    "eks-security-group", {
        vpcId: vpc.id,
        description: "Additional EKS security group",

        tags: {
            Name: "pulumi-eks-sg",
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }
);

export const eksHttpsIngress =
    new aws.vpc.SecurityGroupIngressRule(
        "eks-https-ingress", {
            securityGroupId: eksSecurityGroup.id,
            cidrIpv4: vpc.cidrBlock,
            ipProtocol: "tcp",
            fromPort: 443,
            toPort: 443
        }
    );

export const eksEgress =
    new aws.vpc.SecurityGroupEgressRule(
        "eks-egress", {
            securityGroupId: eksSecurityGroup.id,
            cidrIpv4: "0.0.0.0/0",
            ipProtocol: "-1"
        }
    );