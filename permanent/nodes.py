#!/usr/bin/env python3
"""The permanent testnet's nodes, read and checked: those of nodes.json, and
those of private-nodes.json beside it, if there is one. That one has the nodes
whose addresses aren't published yet, as a JSON list of the same entries.
Beside it, private-peers.txt has the addresses that may connect to them: one
IPv4 address on a line, and what follows a # is a comment. git ignores both
files here (README.md, "The private trial").

    nodes.py check [FILE]   say what they are, or what is wrong (exit 1)
    nodes.py seeds [FILE]   the nodes as bqpcoin's --seed options, one line
    nodes.py peers          the addresses in private-peers.txt, one on a line

With FILE, which can be of either kind, only the nodes in it.
"""
import hashlib
import ipaddress
import json
import re
import sys
from pathlib import Path

FILE = Path(__file__).with_name('nodes.json')
PRIVATE = FILE.with_name('private-nodes.json')
PEERS = FILE.with_name('private-peers.txt')
PORT = 19333  # what the nodes listen on (bqpcoin.service)
CHECKSUM_TAG = b'BQPCOIN/address-checksum/v1'


def node_id_ok(s):
    """Whether S is a whole node ID: bqp1, 64 bytes in hex, and their
    4-byte SHAKE256 checksum (Address::encode in BQPCoin's src/crypto.rs)."""
    if not isinstance(s, str) or not re.fullmatch(r'bqp1[0-9a-f]{136}', s):
        return False
    raw = bytes.fromhex(s[4:])
    tagged = bytes([len(CHECKSUM_TAG)]) + CHECKSUM_TAG + raw[:64]
    return hashlib.shake_256(tagged).digest(4) == raw[64:]


def entries(d):
    """The nodes of a private list, whose JSON is D."""
    if not isinstance(d, list) or not all(isinstance(n, dict) for n in d):
        raise ValueError('not a JSON list of nodes')
    return d


def private():
    """The private list's nodes; none if there is no such file."""
    try:
        return entries(json.loads(PRIVATE.read_text())) if PRIVATE.exists() else []
    except ValueError as e:
        raise ValueError(f'{PRIVATE.name}: {e}') from None


def peers():
    """The addresses in private-peers.txt. A mistake is named by its line, not
    quoted: some are the homes of people who take part."""
    found = []
    for i, line in enumerate(PEERS.read_text().splitlines(), 1):
        address = line.split('#')[0].strip()
        try:
            found += [str(ipaddress.IPv4Address(address))] if address else []
        except ValueError:
            raise ValueError(f'{PEERS.name}: line {i} is not one IPv4 address') from None
    if not found:
        raise ValueError(f'{PEERS.name}: it has no address')
    return found


def load(path=None, private_only=False):
    """nodes.json with the private nodes added, or with PATH's nodes alone.
    Those of a private list are in 'private' too, and with PRIVATE_ONLY PATH
    must be one. ValueError says what is wrong with them."""
    d = json.loads(FILE.read_text())
    if path is None:
        d['private'] = private()
    else:
        given = json.loads(Path(path).read_text())
        published = isinstance(given, dict) and not private_only
        d = {**given, 'private': []} if published else {**d, 'nodes': [], 'private': entries(given)}
    d['nodes'] += d['private']
    alerts = d['alerts']
    if not (type(alerts['hours_without_block']) in (int, float) and alerts['hours_without_block'] > 0):
        raise ValueError('alerts.hours_without_block: not a positive number')
    if type(alerts['disk_percent']) is not int or alerts['disk_percent'] not in range(10, 100, 10):
        raise ValueError('alerts.disk_percent: not one of 10, 20 ... 90, the steps that a status page gives it in')
    seen = set()
    for i, n in enumerate(d['nodes']):
        if set(n) != {'name', 'host', 'port', 'node_id'}:
            raise ValueError(f'node {i + 1}: needs exactly name, host, port and node_id')
        if not re.fullmatch(r'[a-z0-9-]{1,32}', str(n['name'])):
            raise ValueError(f'node {i + 1}: name: only a-z, 0-9 and -, at most 32')
        if not re.fullmatch(r'[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?', str(n['host'])):
            raise ValueError(f'{n["name"]}: host: a DNS name or an IPv4 address')
        if not (type(n['port']) is int and 1 <= n['port'] <= 65535):
            raise ValueError(f'{n["name"]}: port: a whole number from 1 to 65535')
        if not node_id_ok(n['node_id']):
            raise ValueError(f'{n["name"]}: node_id: mistyped or cut short (its checksum is wrong)')
        # One node listed twice, or two at one place, is one seed fewer than
        # the list seems to have.
        for what in (('name', n['name']), ('node_id', n['node_id']), ('host', n['host'].lower(), n['port'])):
            if what in seen:
                raise ValueError(f'{n["name"]}: another node has the same {what[0]}')
            seen.add(what)
    # Every check wants a private node's port closed. A mistyped one is, too, so
    # nothing else would show the mistake.
    for n in d['private']:
        if n['port'] != PORT:
            raise ValueError(f'{n["name"]}: port: not {PORT}, which its node listens on')
    if d['private'] and PEERS.exists():
        allowed = peers()
        for n in d['private']:
            if n['host'] not in allowed:
                raise ValueError(f'{n["name"]}: its host is not an address in {PEERS.name}, so the other nodes would not reach it')
    return d


def main():
    command, *files = sys.argv[1:] or ['']
    if command not in ('check', 'seeds', 'peers') or len(files) > (command != 'peers'):
        sys.exit(__doc__)
    path = files[0] if files else None
    try:
        nodes = peers() if command == 'peers' else load(path)['nodes']
    except (OSError, ValueError, KeyError, TypeError) as e:
        sys.exit(f'{path or "the permanent nodes"}: {"missing " if isinstance(e, KeyError) else ""}{e}')
    if command == 'peers':
        print('\n'.join(nodes))
    elif command == 'check':
        print(f'{len(nodes)} permanent nodes' + ''.join(f'\n  {n["name"]}  {n["host"]}:{n["port"]}' for n in nodes))
    else:
        print(' '.join(f'--seed {n["node_id"]}@{n["host"]}:{n["port"]}' for n in nodes))


if __name__ == '__main__':
    main()
