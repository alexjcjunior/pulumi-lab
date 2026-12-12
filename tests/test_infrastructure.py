import runpy
import sys
from pathlib import Path

import pulumi
from pulumi.runtime import MockResourceArgs, Mocks


class LabMocks(Mocks):
    def __init__(self):
        self.resources = {}

    def new_resource(self, args: MockResourceArgs):
        self.resources[args.name] = args
        return f"{args.name}-id", args.inputs

    def call(self, args):
        raise AssertionError("The lab program should not invoke provider reads in this test.")


@pulumi.runtime.test
def test_program_registers_existing_aws_resources(monkeypatch):
    mocks = LabMocks()
    pulumi.runtime.set_mocks(mocks, project="pulumi-lab", stack="dev", preview=True)
    output_names = set()
    monkeypatch.setattr(pulumi, "export", lambda name, value: output_names.add(name))
    runpy.run_path(str(Path(__file__).resolve().parents[1] / "__main__.py"))

    resources = []
    for name, module in list(sys.modules.items()):
        if name.startswith("components."):
            for value in vars(module).values():
                if isinstance(value, pulumi.CustomResource):
                    resources.append(value)
                elif isinstance(value, list):
                    resources.extend(
                        item for item in value if isinstance(item, pulumi.CustomResource)
                    )

    def verify(urns):
        cluster = mocks.resources["lab-eks"]
        workers = mocks.resources["lab-workers"]
        assert cluster.typ == "aws:eks/cluster:Cluster"
        assert workers.typ == "aws:eks/nodeGroup:NodeGroup"
        assert cluster.inputs["name"] == workers.inputs["clusterName"] == "pulumi-lab-eks"
        assert workers.inputs["scalingConfig"] == {"desiredSize": 2, "minSize": 1, "maxSize": 3}
        # MockMonitor includes the root stack token in the child URN.
        normalized = {urn.replace("pulumi:pulumi:Stack$", "") for urn in urns}
        assert "urn:pulumi:dev::pulumi-lab::aws:eks/nodeGroup:NodeGroup::lab-workers" in normalized
        assert len(mocks.resources) == 31
        assert len(output_names) == 27
        assert {"eksClusterEndpoint", "nodeGroupStatus", "privateAssociationIds"} <= output_names

    return pulumi.Output.all(*(resource.urn for resource in resources)).apply(verify)
