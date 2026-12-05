"""Add or remove one supervised runner CIDR without replacing operator access."""
import ipaddress
import json
import os
from pathlib import Path
import subprocess
import sys
import time


def aws(operation, *args):
    command = ["aws", "eks", operation, *args, "--output", "json",
               "--cli-connect-timeout", "5", "--cli-read-timeout", "10"]
    return json.loads(subprocess.check_output(command, timeout=25))


def cidrs(entries):
    if not isinstance(entries, list) or not entries:
        raise ValueError("Expected a nonempty operator allowlist")
    networks = [ipaddress.IPv4Network(entry) for entry in entries]
    if any(network.prefixlen < 24 for network in networks):
        raise ValueError("Allowlist must contain only IPv4 /24 or narrower networks")
    return sorted({str(network) for network in networks})


def cluster():
    response = aws("describe-cluster", "--name", os.environ["EKS_CLUSTER"])["cluster"]
    if response["arn"] != os.environ["EKS_CLUSTER_ARN"]:
        raise ValueError("Unexpected cluster ARN")
    config = response["resourcesVpcConfig"]
    if config["endpointPrivateAccess"] is not True or config["endpointPublicAccess"] is not True:
        raise ValueError("Expected both private and restricted public access")
    return response["status"], cidrs(config["publicAccessCidrs"])


def update(entries):
    config = json.dumps({"publicAccessCidrs": entries})
    return aws("update-cluster-config", "--name", os.environ["EKS_CLUSTER"],
               "--resources-vpc-config", config)["update"]["id"]


def wait_for_update(update_id):
    deadline = time.monotonic() + 420
    while time.monotonic() < deadline:
        status = aws("describe-update", "--name", os.environ["EKS_CLUSTER"],
                     "--update-id", update_id)["update"]["status"]
        if status == "Successful":
            return
        if status != "InProgress":
            raise RuntimeError(f"EKS update {update_id} ended with {status}")
        time.sleep(10)
    raise TimeoutError(f"EKS update {update_id} exceeded the polling deadline")


def main(action, journal):
    permanent = cidrs(json.loads(os.environ["EKS_OPERATOR_CIDRS"]))
    status, current = cluster()
    if action == "open":
        if status != "ACTIVE" or current != permanent:
            raise ValueError("Endpoint differs from approved baseline or cluster is busy")
        address = ipaddress.IPv4Address(os.environ["RUNNER_IPV4"].strip())
        if not address.is_global:
            raise ValueError("Expected a publicly routable runner IPv4 address")
        runner = f"{address}/32"
        temporary = sorted(set(permanent + [runner]))
        with journal.open("x") as stream:
            json.dump({"before": permanent, "during": temporary}, stream)
        if temporary != permanent:
            update_id = update(temporary)
            print(f"Runner access update: {update_id}", flush=True)
            wait_for_update(update_id)
        if cluster()[1] != temporary:
            raise RuntimeError("Runner access allowlist verification failed")
    elif action == "restore":
        saved = json.loads(journal.read_text())
        before, during = cidrs(saved["before"]), cidrs(saved["during"])
        if before != permanent:
            raise ValueError("Journal differs from approved baseline")
        deadline = time.monotonic() + 420
        while status == "UPDATING" and time.monotonic() < deadline:
            time.sleep(10)
            status, current = cluster()
        if status != "ACTIVE" or current not in (before, during):
            raise RuntimeError("Concurrent or incomplete endpoint change; operator recovery required")
        if current != before:
            wait_for_update(update(before))
        if cluster()[1] != before:
            raise RuntimeError("Endpoint restoration verification failed")
        print("Original endpoint configuration verified")
    else:
        raise ValueError("Expected open or restore")


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]))
