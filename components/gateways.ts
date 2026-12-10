import * as aws from "@pulumi/aws";
import { vpc } from "./vpc";

export const internetGateway = new aws.ec2.InternetGateway(
    "lab-igw", {
        vpcId: vpc.id,
        tags: {
            Name: "pulumi-lab-igw",
            Environment: "dev",
            ManagedBy: "Pulumi"
        }
    }
);
