#!/usr/bin/env python3
"""The testnet VMs past their lease, for the safeguard workflow.

Reads `gcloud compute instances list --format json` (filtered to bqpcoin-*)
on standard input and prints "NAME ZONE" for each VM to delete:
* a VM with a `bqpcoin-lease` label (Unix seconds, set by deploy and qualify)
  whose time has come;
* a VM without a valid lease, created more than LEASE_HOURS hours ago (a VM
  made by hand or by an older deploy is still bounded).

    expired.py [--now UNIX] [--lease-hours H] < instances.json
"""
import argparse
import datetime
import json
import sys


def created(ts):
    return datetime.datetime.fromisoformat(ts).timestamp()


def expired(instances, now, lease_hours):
    out = []
    for vm in instances:
        name = vm.get('name', '')
        if not name.startswith('bqpcoin-'):
            continue
        zone = vm.get('zone', '').rsplit('/', 1)[-1]
        lease = (vm.get('labels') or {}).get('bqpcoin-lease', '')
        if lease.isdigit():
            due = int(lease) <= now
        else:
            due = created(vm['creationTimestamp']) + lease_hours * 3600 <= now
        if due:
            out.append((name, zone))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--now', type=int, default=None)
    ap.add_argument('--lease-hours', type=float, default=72)
    a = ap.parse_args()
    now = a.now if a.now is not None else int(datetime.datetime.now(datetime.timezone.utc).timestamp())
    for name, zone in expired(json.load(sys.stdin), now, a.lease_hours):
        print(name, zone)


if __name__ == '__main__':
    main()
