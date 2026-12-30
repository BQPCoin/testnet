#!/usr/bin/env python3
"""Whether the private trial can start (README.md, "The private trial"). Run it
on your own computer while nobody but the three nodes may connect to them:

    preflight.py PRIVATE_NODES_JSON

The hourly check (watch.py) can't say this. It doesn't know how many nodes
there should be, and it gives one without peers half an hour to find some. This
one wants, besides all that the hourly check does: exactly three nodes, each
with a new status, the same release and latest block, and the other two as its
peers. A status says only how many peers a node has. So nobody else may be able
to connect yet: private-peers.txt, beside this script, has just the three.

Exits 1 if anything is missing. It only looks, and shows no address.
"""
import re
import sys
import time

import nodes
import watch

NODES = 3
FRESH = 180  # seconds: a status is written every minute
TOO_OLD = '0.1.0-rc.1'  # the one release before those the trial is for


def missing(config, allowed, seen, now):
    """What keeps the trial from starting, in sentences."""
    found = [text for _, text in watch.problems(config, seen, now, stale=FRESH)]
    if len(config['nodes']) != NODES:
        found.insert(0, f"the list of nodes has {len(config['nodes'])}, not {NODES}")
    if set(allowed) != {node['host'] for node in config['nodes']}:
        found.append(f"{nodes.PEERS.name} has an address that isn't one of the nodes': "
                     "nobody else is to connect before this check has passed")
    known = {node['name']: s for node, (_, _, s) in zip(config['nodes'], seen) if s and 'height' in s}
    releases = set()
    for name, s in known.items():
        if s['peers'] < NODES - 1:
            found.append(f"{name} has {s['peers']} peer(s): it isn't connected to both other nodes")
        elif s['peers'] >= NODES:
            found.append(f"{name} has {s['peers']} peers: it isn't connected to the other nodes only")
        if s['time'] - now > FRESH:
            found.append(f"{name}'s clock is {watch.duration(s['time'] - now)} ahead of this computer's: its status may be old")
        release = s.get('version')
        if not isinstance(release, str) or not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?', release):
            found.append(f"{name}'s status doesn't say which release it runs")
            continue
        releases.add(release)
        if release == TOO_OLD:
            found.append(f"{name} runs {TOO_OLD}, which is too old for the trial")
    if len(releases) > 1:
        found.append("the nodes don't run the same release")
    if len({s['tip'] for s in known.values()}) > 1:
        found.append("the nodes don't have the same latest block")
    return found


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    try:
        config, allowed = nodes.load(sys.argv[1], private_only=True), nodes.peers()
    except (OSError, ValueError, KeyError, TypeError) as e:
        sys.exit(f'NOT READY: {"missing " if isinstance(e, KeyError) else ""}{e}')
    seen = watch.look_at_all(config)
    watch.show(config, seen)
    found = missing(config, allowed, seen, time.time())
    if found:
        print('NOT READY:', *(f'* {text}.' for text in found), sep='\n', flush=True)
        sys.exit('After a change, give the nodes a minute or two before you run this again.')
    print(f'ready: {NODES} nodes, each with the other two as its only peers')


if __name__ == '__main__':
    main()
