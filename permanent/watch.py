#!/usr/bin/env python3
"""The hourly check of the permanent testnet (.github/workflows/watch.yml, and
for nodes that aren't published yet private-watch.yml, in a private repository).

Looks at every listed node (nodes.py) from outside: whether its peer port
answers, and what its status page says of the node, the chain and the disk.
It keeps one GitHub issue: opened when something is wrong, commented on when
that changes, closed when nothing is wrong any more. README.md ("When the
hourly check opens an issue") says what to do about each problem.

The issue and the log name the nodes, and show no host, address or network.
With a private list it checks nothing in a repository that isn't private.

Needs GITHUB_REPOSITORY, and GH_TOKEN with issues: write. WATCH_PEER_PORT=no
leaves the peer ports out, for nodes whose firewalls don't admit GitHub to them.
WATCH_PAUSE overrides the seconds between two tries (tests).
"""
import concurrent.futures
import http.client
import json
import os
import re
import socket
import subprocess
import sys
import time

import nodes

TRIES = 3
PAUSE = float(os.environ.get('WATCH_PAUSE', 20))
TEST_PORT = os.environ.get('WATCH_PEER_PORT') != 'no'
STATUS_PORT = 19335
STALE = 600    # seconds: the status is written every minute
ALONE = 1800   # seconds without a peer: a node that starts finds one sooner
BEHIND = 3     # blocks: fewer are the ordinary lag, or two blocks found at once
MARK = 'permanent-testnet-watch'
BOT = 'github-actions[bot]'
GUIDE = 'https://github.com/BQPCoin/testnet#when-the-hourly-check-opens-an-issue'


def checked(s):
    """S, if it is a status as permanent/health writes them. A status comes
    from a public page and ends up in a public issue, so nothing else of it
    is used: ValueError. Its latest blocks must run up to its tip without a
    gap, or it says nothing certain about the chain it is on."""
    def need(ok):
        if not ok:
            raise ValueError('not a status')

    def number(v):
        need(type(v) is int and 0 <= v < 1 << 53)

    def block(v):
        need(isinstance(v, str) and re.fullmatch(r'[0-9a-f]{128}', v))
    need(isinstance(s, dict) and s.get('node') in ('ok', 'no answer', 'storage failed'))
    number(s.get('time'))
    number(s.get('disk_used_percent'))
    if 'no_peers_since' in s:
        number(s['no_peers_since'])
    if s['node'] == 'ok' or 'height' in s:
        number(s.get('height'))
        number(s.get('tip_time'))
        need(nodes.node_id_ok(s.get('node_id')))
        block(s.get('tip'))
        recent, top = s.get('recent'), s['height']
        need(isinstance(recent, dict) and recent.get(str(top)) == s['tip'])
        need(set(recent) == {str(h) for h in range(top + 1 - len(recent), top + 1)})
        for b in recent.values():
            block(b)
    return s


def fetch(ip, node_id):
    page = http.client.HTTPConnection(ip, STATUS_PORT, timeout=10)
    try:
        page.request('GET', f'/{node_id}')
        return checked(json.loads(page.getresponse().read(1 << 16)))
    finally:
        page.close()


def look(node):
    """What NODE shows: its IPv4 address, whether its peer port answers (None:
    not tested), and its status. The first and last are None if TRIES tries
    didn't get them."""
    ip, port, status = None, False if TEST_PORT else None, None
    for attempt in range(TRIES):
        if attempt:
            time.sleep(PAUSE)
        try:
            ip = ip or socket.getaddrinfo(node['host'], None, socket.AF_INET, socket.SOCK_STREAM)[0][4][0]
        except OSError:
            continue
        if port is False:
            try:
                # Only whether it accepts: a full connection would tell the
                # network this machine's address every hour.
                socket.create_connection((ip, node['port']), timeout=10).close()
                port = True
            except OSError:
                pass
        if status is None:
            try:
                status = fetch(ip, node['node_id'])
            except (OSError, ValueError, RecursionError, http.client.HTTPException):
                pass
        if port is not False and status:
            break
    return ip, port, status


def duration(seconds):
    minutes = int(seconds) // 60
    return f'{minutes // 60} h {minutes % 60} min' if minutes >= 60 else f'{minutes} min'


def listed(names):
    return ' and '.join([', '.join(names[:-1]), names[-1]] if len(names) > 1 else names)


def problems(config, seen, now):
    """What is wrong, as (key, sentence). A problem keeps its key for as long
    as there is nothing new to say about it."""
    found, chain, networks = [], {}, {}
    limit = config['alerts']['disk_percent']
    for node, (ip, port, s) in zip(config['nodes'], seen):
        name = node['name']

        def wrong(key, text):
            found.append((f'{name} {key}', text))
        if ip is None:
            wrong('dns', f"{name}'s DNS name has no IPv4 address")
            continue
        networks.setdefault(ip.rsplit('.', 2)[0], []).append(name)
        if port is False and s is None:
            wrong('down', f'{name} is down: neither its peer port nor its status page answers')
            continue
        if port is False:
            wrong('port', f"{name}'s peer port, TCP {node['port']}, doesn't answer")
        if s is None:
            wrong('page', f"{name}'s status page, TCP {STATUS_PORT}, gives no valid status: its disk and chain are unchecked")
            continue
        if now - s['time'] > STALE:
            wrong('stale', f"{name}'s status is {duration(now - s['time'])} old: its disk and chain are unchecked")
            continue
        if s['disk_used_percent'] >= limit:
            # A new key, so a new comment, at every further ten percent.
            wrong(f"disk {s['disk_used_percent']}", f"{name}'s disk is at least {s['disk_used_percent']}% full")
        alone = now - s.get('no_peers_since', now)
        if alone > ALONE:
            wrong('peers', f'{name} has had no peers for {duration(alone)}')
        if s['node'] == 'storage failed':
            wrong('storage', f"{name}'s node can't store blocks: its disk is full or failing")
        elif s['node'] == 'no answer':
            wrong('node', f"{name}'s node isn't running, or doesn't answer")
        if 'height' in s:
            if s['node_id'] != node['node_id']:
                wrong('identity', f"{name}'s node ID isn't the listed one, so nodes that have it as a seed refuse it")
            chain[name] = s
    for names in networks.values():
        if len(names) > 1:
            found.append((f"network {' '.join(names)}", f'{listed(names)} are in one network (their addresses share a /16): '
                                                        'a node connects to only one of them'))
    if not chain:
        return found
    best = max(chain.values(), key=lambda s: s['height'])
    for name, s in chain.items():
        if best['height'] - s['height'] > BEHIND:
            found.append((f'{name} behind', f"{name} is {best['height'] - s['height']} blocks behind"))
    # Nodes may differ for a while about the last blocks, never about older ones.
    near = {name: s for name, s in chain.items() if best['height'] - s['height'] <= BEHIND}
    at = str(max(0, min(s['height'] for s in near.values()) - BEHIND))
    sides = {}
    for name, s in near.items():
        if at in s['recent']:
            sides.setdefault(s['recent'][at], []).append(name)
        else:
            found.append((f'{name} blocks', f"{name}'s status doesn't show its block at height {at}: its chain wasn't compared"))
    if len(sides) > 1:
        found.insert(0, ('split', f'The nodes are on different chains at height {at}: '
                         + '; '.join(f'{listed(names)} on {block[:16]}…' for block, names in sides.items())))
    age = now - best['tip_time']
    if best['height'] and age > config['alerts']['hours_without_block'] * 3600:
        found.insert(0, ('no block', f"No block for {duration(age)}: the chain stands at height {best['height']}"))
    return found


def gh(method, path='', **fields):
    """One call of GitHub's REST API, on this repository or on PATH in it. `gh`
    reads GH_TOKEN and prints errors."""
    cmd = ['gh', 'api', '-X', method, f"repos/{os.environ['GITHUB_REPOSITORY']}{'/' if path else ''}{path}"]
    body = json.dumps(fields) if fields else None
    return json.loads(subprocess.run(cmd + (['--input', '-'] if body else []), input=body, text=True, check=True,
                                     stdout=subprocess.PIPE).stdout)


def open_issue():
    """This check's open issue, or None. Only the workflow's own counts:
    anyone can open one that looks like it."""
    for page in range(1, 100):
        issues = gh('GET', f'issues?state=open&per_page=100&page={page}')
        for i in issues:
            if i['user']['login'] == BOT and f'<!-- {MARK} ' in (i['body'] or ''):
                return i
        if len(issues) < 100:
            return None


def report(found, now):
    """Brings the issue in line with what is wrong now."""
    issue = open_issue()
    if not found:
        if issue:
            gh('POST', f"issues/{issue['number']}/comments", body='Nothing is wrong any more.')
            gh('PATCH', f"issues/{issue['number']}", state='closed')
        return
    keys = json.dumps(sorted(key for key, _ in found))
    if issue and f'<!-- {MARK} {keys} -->' in issue['body']:
        return
    items = '\n'.join(f'* {text}.' for _, text in found)
    title = f'Permanent testnet: {found[0][1]}' + (f' (and {len(found) - 1} more)' if len(found) > 1 else '')
    body = (f'At {time.strftime("%Y-%m-%d %H:%M", time.gmtime(now))} UTC:\n\n{items}\n\n[What to do]({GUIDE}). '
            f'This issue gets a comment when that changes, and is closed when nothing is wrong.\n\n<!-- {MARK} {keys} -->')
    if issue:
        # The comment first: it is what notifies people. If it fails, the
        # issue still has the old keys, and the next check tries again.
        gh('POST', f"issues/{issue['number']}/comments", body=f'Now:\n\n{items}')
        gh('PATCH', f"issues/{issue['number']}", title=title[:250], body=body)
    else:
        gh('POST', 'issues', title=title[:250], body=body)


def main():
    config = nodes.load()
    if nodes.private() and not gh('GET')['private']:
        sys.exit('This repository is public, and so are its files, its log and its issues. It must not have a private list '
                 'of nodes, and none of them was checked. See https://github.com/BQPCoin/testnet#the-private-trial')
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        seen = list(pool.map(look, config['nodes']))
    now = time.time()
    for node, (_, port, s) in zip(config['nodes'], seen):
        print(f"{node['name']}: peer port {'open' if port else 'CLOSED' if TEST_PORT else 'not tested'}, "
              + (f"node {s['node']}, height {s.get('height', '?')}, disk at least {s['disk_used_percent']}% full" if s else 'no valid status'))
    found = problems(config, seen, now)
    print('\n'.join(f'PROBLEM: {text}' for _, text in found)
          or ('nothing is wrong' if config['nodes'] else 'no nodes are listed yet'))
    report(found, now)


if __name__ == '__main__':
    main()
