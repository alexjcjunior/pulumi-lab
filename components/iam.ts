import * as aws from "@pulumi/aws";

// IAM Role do EKS Control Plane
export const clusterRole = new aws.iam.Role(
    "eks-cluster-role", {
        name: "pulumi-eks-cluster-role",

        assumeRolePolicy: JSON.stringify({
            Version: "2012-10-17",
            Statement: [{
                Effect: "Allow",
                Principal: {
                    Service: "eks.amazonaws.com"
                },
                Action: "sts:AssumeRole"
            }]
        }),

        tags: {
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }
);

// Policy do Control Plane
export const clusterPolicy =
    new aws.iam.RolePolicyAttachment(
        "eks-cluster-policy", {
            role: clusterRole.name,
            policyArn:
                "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
        }
    );

// IAM Role dos Worker Nodes
export const nodeRole = new aws.iam.Role(
    "eks-node-role", {
        name: "pulumi-eks-node-role",

        assumeRolePolicy: JSON.stringify({
            Version: "2012-10-17",
            Statement: [{
                Effect: "Allow",
                Principal: {
                    Service: "ec2.amazonaws.com"
                },
                Action: "sts:AssumeRole"
            }]
        }),

        tags: {
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }
);

// Policies dos Worker Nodes
const nodePolicies = [
    "AmazonEKSWorkerNodePolicy",
    "AmazonEC2ContainerRegistryPullOnly",
    "AmazonEKS_CNI_Policy"
];

export const nodePolicyAttachments = nodePolicies.map(
    policy =>
        new aws.iam.RolePolicyAttachment(
            `node-${policy}`, {
                role: nodeRole.name,
                policyArn:
                    `arn:aws:iam::aws:policy/${policy}`
            }
        )
);