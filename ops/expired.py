#!/usr/bin/env python3
"""The testnet VMs past their lease, for the safeguard workflow.

Reads `gcloud compute instances list --format json` (filtered to bqpcoin-*)
on standard input and prints "NAME ZONE" for each VM to delete:
* a VM with a `bqpcoin-lease` label (Unix seconds, set by deploy and qualify)
  whose time has come;
* a VM without a valid lease, created more than LEASE_HOURS hours ago (a VM
  made by hand or by an older deploy is still bounded).

    expired.py [--now UNIX] [--lease-hours H] [--allow NAME@ZONE,...] < instances.json

With --allow, only VMs whose name and zone are both one of those pairs are
considered, before either expiry rule (the safeguard passes the testnet's
own: the five hosts and bqpcoin-qualify, each in its configured zone).
Compute Engine allows one name in several zones, so a name alone isn't
enough. Each line also carries the VM's instance ID, which the safeguard
re-checks before deleting.
"""
import argparse
import datetime
import json
import sys


def created(ts):
    return datetime.datetime.fromisoformat(ts).timestamp()


def due(vm, now, lease_hours):
    """Whether one VM (gcloud's JSON) is past its lease."""
    lease = (vm.get('labels') or {}).get('bqpcoin-lease', '')
    if lease.isdigit():
        return int(lease) <= now
    return created(vm['creationTimestamp']) + lease_hours * 3600 <= now


def expired(instances, now, lease_hours, allow=None):
    out = []
    for vm in instances:
        name = vm.get('name', '')
        zone = vm.get('zone', '').rsplit('/', 1)[-1]
        if not name.startswith('bqpcoin-') or (allow is not None and (name, zone) not in allow):
            continue
        if due(vm, now, lease_hours):
            out.append((name, zone, str(vm.get('id', ''))))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--now', type=int, default=None)
    ap.add_argument('--lease-hours', type=float, default=72)
    ap.add_argument('--allow', default=None)
    ap.add_argument('--recheck', metavar='ID', default=None,
                    help='read one VM (gcloud describe --format json) and exit 0 only if it is still '
                         'that instance and still past its lease')
    a = ap.parse_args()
    now = a.now if a.now is not None else int(datetime.datetime.now(datetime.timezone.utc).timestamp())
    if a.recheck is not None:
        vm = json.load(sys.stdin)
        if str(vm.get('id', '')) != a.recheck:
            print(f'{vm.get("name")}: replaced (instance {vm.get("id")}, not {a.recheck}): kept')
            sys.exit(1)
        if not due(vm, now, a.lease_hours):
            print(f'{vm.get("name")}: lease renewed: kept')
            sys.exit(1)
        sys.exit(0)
    allow = {tuple(p.split('@', 1)) for p in a.allow.split(',')} if a.allow else None
    for name, zone, ident in expired(json.load(sys.stdin), now, a.lease_hours, allow):
        print(name, zone, ident)


if __name__ == '__main__':
    main()
