#!/usr/bin/env bash
# permanent/watch.py and permanent/preflight.py against stand-in nodes, each on
# a loopback address in a /16 of its own, and a stub gh that keeps the issues in
# a file.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "watch.py, preflight.py"
mkdir -p "$tmp/bin" "$tmp/permanent" "$tmp/nodes"
cp "$root/permanent/"*.py "$tmp/permanent/"

# A stand-in node. $tmp/nodes/N.json is what its status page answers, to a
# request for the node ID and to no other. N.json.tried is there once somebody
# has connected to one of its ports.
cat > "$tmp/node.py" <<'PY'
import http.server, os, socket, sys, threading
name, ip, ports, status, node_id = sys.argv[1:]
def tried(): open(status + '.tried', 'w').close()
class Page(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != '/' + node_id: return
        body = open(status, 'rb').read()
        self.send_response(200); self.send_header('Content-Length', str(len(body))); self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a): pass
class Pages(http.server.ThreadingHTTPServer):
    def verify_request(self, *a): tried(); return True
if 'peer' in ports:
    peer = socket.create_server((ip, 19333))
    threading.Thread(target=lambda: [(peer.accept()[0].close(), tried()) for _ in iter(int, 1)], daemon=True).start()
page = Pages((ip, 19335), Page) if 'page' in ports else None
open(status + '.up', 'w').close()
page.serve_forever() if page else threading.Event().wait()
PY
declare -A pid
stop() { for n in "$@"; do if [ -n "${pid[$n]:-}" ]; then kill "${pid[$n]}"; wait "${pid[$n]}" 2>/dev/null || true; pid[$n]=""; fi; done; }
trap 'stop 1 2 3; rm -rf "$tmp"' EXIT
# start N [PORTS]: node N, with its peer port and its status page, or one.
start() {
    stop "$1"
    rm -f "$tmp/nodes/$1.json.up"
    python3 "$tmp/node.py" "seed$1" "127.$1.0.1" "${2:-peer page}" "$tmp/nodes/$1.json" "${ids[$1]}" &
    pid[$1]=$!
    for _ in $(seq 100); do [ -e "$tmp/nodes/$1.json.up" ] && return; sleep 0.05; done
    bad "stand-in node $1 didn't start"
}
# status N [CHANGES] [CODE]: writes node N's status: a healthy node at height
# 100, with CHANGES, a Python expression for a dict (time: seconds from now;
# chain: a letter and the height it splits off at), then changed by CODE,
# which finds it in s.
cat > "$tmp/status.py" <<'PY'
import hashlib, json, sys, time
n, out, change = int(sys.argv[1]), sys.argv[2], eval(sys.argv[3])
s = {'time': 0, 'node': 'ok', 'disk_used_percent': 40, 'node_id': '', 'version': '0.1.0-rc.2', 'height': 100, 'peers': 2,
     'tip_time': -300, 'chain': ('a', 0)}
s.update(change)
tag = b'BQPCOIN/address-checksum/v1'
raw = bytes([s.pop('id', n)]) * 64
s['node_id'] = 'bqp1' + (raw + hashlib.shake_256(bytes([len(tag)]) + tag + raw).digest(4)).hex()
side, since = s.pop('chain')
block = lambda h: hashlib.shake_256(f'{side if h >= since else "a"}{h}'.encode()).hexdigest(64)
s['recent'] = {str(h): block(h) for h in range(max(0, s['height'] - 11), s['height'] + 1)}
s['tip'] = block(s['height'])
s['time'] = int(time.time()) + s['time']
s['tip_time'] = int(time.time()) + s['tip_time']
exec(sys.argv[4])
json.dump(s, open(out, 'w'))
PY
status() { python3 "$tmp/status.py" "$1" "$tmp/nodes/$1.json" "${2:-{\}}" "${3:-}"; }
id() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["node_id"])' "$tmp/nodes/$1.json"; }
for n in 1 2 3; do status $n; ids[n]=$(id $n); done
# entries NAME=HOST...: those nodes as a JSON list (N of seedN gives its ID).
entries() {
    local n nodes=""
    for n in "$@"; do nodes+="${nodes:+, }{\"name\": \"${n%=*}\", \"host\": \"${n#*=}\", \"port\": 19333, \"node_id\": \"${ids[${n:4:1}]}\"}"; done
    echo "[$nodes]"
}
# list NAME=HOST...: nodes.json with those nodes.
list() { echo "{\"alerts\": {\"hours_without_block\": 3, \"disk_percent\": 70}, \"nodes\": $(entries "$@")}" > "$tmp/permanent/nodes.json"; }
three() { list seed1=127.1.0.1 seed2=127.2.0.1 seed3=127.3.0.1; }

# GitHub: $tmp/issues.json, and each call that changes something in $tmp/calls.
cat > "$tmp/bin/gh" <<PY
#!/usr/bin/env python3
import json, os, re, sys
store = '$tmp/issues.json'
issues = json.load(open(store)) if os.path.exists(store) else []
api, _, method, path = sys.argv[1:5]
fields = json.load(sys.stdin) if '--input' in sys.argv else {}
assert api == 'api' and path.startswith('repos/o/r'), sys.argv
if os.environ.get('GITHUB_DOWN'): sys.exit('gh: HTTP 503')
path = path[len('repos/o/r/'):]
if method == 'GET' and not path:
    result = {'private': os.environ['GITHUB_IS'] == 'private'}
elif method == 'GET':
    page = int(re.fullmatch(r'issues\?state=open&per_page=100&page=(\d+)', path)[1])
    result = [i for i in issues if i['state'] == 'open'][::-1][100 * (page - 1):100 * page]
else:
    print(method, path, json.dumps(fields), file=open('$tmp/calls', 'a'))
    if path == 'issues':
        result = {'number': len(issues) + 1, 'state': 'open', 'user': {'login': 'github-actions[bot]'}, 'comments': [], **fields}
        issues.append(result)
    elif path.endswith('/comments'):
        result = issues[int(path.split('/')[1]) - 1]; result['comments'].append(fields['body'])
    else:
        result = issues[int(path.split('/')[1]) - 1]; result.update(fields)
    json.dump(issues, open(store, 'w'))
print(json.dumps(result))
PY
chmod +x "$tmp/bin/gh"
# watch: one check, in a public repository. What it prints and what it sends
# GitHub is kept in $tmp/shown.
watch() {
    local rc=0
    : > "$tmp/calls"
    env PATH="$tmp/bin:$PATH" GITHUB_REPOSITORY=o/r GITHUB_IS=public WATCH_PAUSE="${PAUSE:-0}" \
        "${check[@]}" 2>&1 | tee -a "$tmp/shown" || rc=$?
    cat "$tmp/calls" >> "$tmp/shown"
    return $rc
}
check=(python3 "$tmp/permanent/watch.py")
clean() { rm -f "$tmp/issues.json"; }
calls() { cat "$tmp/calls"; }
# quiet DESCRIPTION: it runs and tells GitHub nothing.
quiet() { if watch > "$tmp/out" 2>&1 && [ ! -s "$tmp/calls" ]; then ok "$1"; else bad "$1"; cat "$tmp/out" "$tmp/calls" | sed 's/^/    | /'; fi; }
# opens DESCRIPTION TEXT: with no issue yet, it opens one that says TEXT.
opens() {
    clean
    watch > "$tmp/out" 2>&1 || cat "$tmp/out"
    contains "$1" "$(grep '^POST issues ' "$tmp/calls" || calls)" "$2"
}

list; quiet "no nodes yet: nothing to say"
three; for n in 1 2 3; do start $n; done
quiet "three healthy nodes: nothing to say"

status 1 "{'disk_used_percent': 60}"; quiet "a disk below the limit: nothing to say"
status 1 "{'disk_used_percent': 70}"
opens "  ...at the limit: an issue" "Permanent testnet: seed1's disk is at least 70% full\""
quiet "  ...and an hour later, nothing new"
status 1 "{'disk_used_percent': 80}"; watch > /dev/null
contains "  ...but a comment at 80%" "$(calls)" "POST issues/1/comments"
stop 2; watch > /dev/null
contains "a node down as well: a comment" "$(calls)" "seed2 is down: neither its peer port nor its status page answers"
quiet "  ...once"
start 2; status 1; watch > /dev/null
contains "all well again: a comment" "$(calls)" "POST issues/1/comments {\"body\": \"Nothing is wrong any more.\"}"
contains "  ...and the issue is closed" "$(calls)" 'PATCH issues/1 {"state": "closed"}'
quiet "  ...and stays closed"
stop 3; watch > /dev/null
contains "the next problem: a new issue" "$(calls)" "POST issues {"
start 3

start 1 page; opens "a closed peer port" "seed1's peer port, TCP 19333, doesn't answer"
start 1 peer; opens "no status page" "seed1's status page, TCP 19335, gives no valid status"
start 1
status 1 "{'time': -3700}"; opens "a status an hour old" "seed1's status is 1 h 1 min old"
status 1 "{'node': 'storage failed'}"; opens "a failed store" "seed1's node can't store blocks"
echo "{\"time\": $(date +%s), \"node\": \"no answer\", \"disk_used_percent\": 40}" > "$tmp/nodes/1.json"
opens "a node that doesn't answer" "seed1's node isn't running, or doesn't answer"
status 1 "{'id': 9}"; opens "another identity" "seed1's node ID isn't the listed one"
echo '{"node": "starting"}' > "$tmp/nodes/1.json"; opens "a status that isn't there yet" "seed1's status page, TCP 19335, gives no valid status"
status 1 "{'node': 'ok @everyone'}"; opens "a state there is no such thing as" "seed1's status page, TCP 19335, gives no valid status"
status 1 "{'peers': None}"; opens "a status that doesn't say how many peers" "seed1's status page, TCP 19335, gives no valid status"
for junk in '<b>@everyone</b>' '[[[[' "{\"time\": 1, \"node\": \"ok\", \"disk_used_percent\": \"@everyone\"}"; do
    echo "$junk" > "$tmp/nodes/1.json"
    opens "what isn't a status: $junk" "seed1's status page, TCP 19335, gives no valid status"
    lacks "  ...isn't repeated" "$(calls)" everyone
done

for n in 1 2 3; do status $n "{'tip_time': -4 * 3600}"; done
opens "no block for four hours" "Permanent testnet: No block for 4 h 0 min: the chain stands at height 100"
status 2 "{'height': 101, 'tip_time': -60}"; clean; quiet "  ...but one node has a new one: nothing to say"
for n in 1 2 3; do status $n "{'height': 0, 'tip_time': -10**7}"; done; quiet "a chain not started: nothing to say"
for n in 1 2 3; do status $n; done
status 3 "{'height': 97}"; quiet "three blocks behind: nothing to say"
status 3 "{'height': 95}"; opens "five behind" "seed3 is 5 blocks behind"
status 3 "{'height': 101, 'chain': ('b', 99)}"; clean; quiet "different last blocks: nothing to say"
status 3 "{'height': 98, 'chain': ('b', 90)}"; opens "different older blocks" "The nodes are on different chains at height 95: seed1 and seed2 on "
# Without every node's block at that height nothing was compared: that is no
# all-clear, least of all for an open issue.
# unsure DESCRIPTION CODE TEXT: node 3's status changed by CODE, after the split.
unsure() {
    status 3 "{'height': 100, 'chain': ('b', 90)}"; clean; watch > /dev/null
    status 3 "{'height': 100, 'chain': ('b', 90)}" "$2"; watch > "$tmp/out" 2>&1 || cat "$tmp/out"
    contains "$1: said" "$(calls)" "$3"
    lacks "  ...and the issue stays open" "$(calls)" '"state": "closed"'
    status 3 "{}" "$2"; opens "  ...or is opened, with nothing else wrong" "$3"
}
invalid="seed3's status page, TCP 19335, gives no valid status"
unsure "a status without blocks" "s['recent'] = {}" "$invalid"
unsure "one whose blocks don't end at its tip" "s['tip'] = '0' * 128" "$invalid"
unsure "one whose blocks end below its tip" "del s['recent']['100']" "$invalid"
unsure "one with a gap in its blocks" "del s['recent']['97']" "$invalid"
unsure "one with a block above its tip" "s['recent']['101'] = '0' * 128" "$invalid"
unsure "one with too few blocks" "s['recent'] = {'100': s['tip']}" "seed3's status doesn't show its block at height 97: its chain wasn't compared"
status 3; watch > /dev/null
contains "all three on one chain again: closed" "$(calls)" '{"state": "closed"}'

now=$(date +%s)
status 1 "{'no_peers_since': $((now - 1200))}"; clean; quiet "no peers for 20 minutes: nothing to say"
status 1 "{'no_peers_since': $((now - 5400))}"; opens "no peers for an hour and a half" "seed1 has had no peers for 1 h 30 min"
status 1 "{'no_peers_since': $((now - 9000))}"; quiet "  ...and an hour later, nothing new"
status 1
list seed1=127.1.0.1 seed2=127.2.0.1 seed3=no-such-host.invalid; opens "a name that isn't in DNS" "seed3's DNS name has no IPv4 address"
list seed1=127.1.0.1 seed2=localhost seed3=127.0.0.1; stop 1 2 3
opens "two nodes in one /16" "seed2 and seed3 are in one network (their addresses share a /16)"

three; for n in 1 3; do start $n; done; clean
(sleep 1.5; exec python3 "$tmp/node.py" seed2 127.2.0.1 "peer page" "$tmp/nodes/2.json" "${ids[2]}") & pid[2]=$!
PAUSE=2 quiet "a node that answers on the second try: nothing to say"
echo '[{"number": 1, "state": "open", "user": {"login": "someone"}, "body": "<!-- permanent-testnet-watch [\"seed3 down\"] -->"}]' > "$tmp/issues.json"
stop 3; watch > /dev/null
contains "someone else's look-alike issue isn't used" "$(calls)" "POST issues {"
GITHUB_DOWN=1 refuses "GitHub not answering fails the run" watch

# The private trial's repository: private-nodes.json, and a checkout of this
# one with nothing published. watch now does what private-watch.yml says.
list; start 3; clean
mkdir -p "$tmp/trial/testnet"; mv "$tmp/permanent" "$tmp/trial/testnet/"
entries seed1=127.1.0.1 seed2=127.2.0.1 seed3=127.3.0.1 > "$tmp/trial/private-nodes.json"
sed -n '/^        run: |$/,$p' "$root/permanent/private-watch.yml" | sed 1d > "$tmp/trial/run"
[ "$(wc -l < "$tmp/trial/run")" = 2 ] || bad "private-watch.yml isn't what this test expects: $(cat "$tmp/trial/run")"
check=(env -C "$tmp/trial" GITHUB_IS=private bash -e run)
for n in 1 2 3; do start $n page; done
quiet "three private nodes, which don't let GitHub in: nothing to say"
contains "  ...but they were checked" "$(cat "$tmp/out")" "seed3: peer port closed to strangers, node ok, height 100, 2 peer(s)"
start 3; opens "one that lets everyone in" "seed3's peer port, TCP 19333, lets strangers in: it answered this check, which isn't on its list"
stop 3; opens "a private node down" "seed3's status page, TCP 19335, gives no valid status"

# The check before the trial: its own list, and the addresses that may connect.
allowed=$tmp/trial/testnet/permanent/private-peers.txt
preflight() { WATCH_PAUSE=0 python3 -B "$tmp/trial/testnet/permanent/preflight.py" "$tmp/trial/private-nodes.json" 2>&1 | tee -a "$tmp/shown"; }
# ready DESCRIPTION / not_ready DESCRIPTION TEXT...: every TEXT is a reason, and there is no other.
ready() { check "$1" preflight; contains "  ...it says so" "$(cat "$tmp/out")" "ready: 3 nodes, each with the other two as its only peers"; }
not_ready() {
    local text; refuses "$1" preflight; shift
    for text in "$@"; do contains "  ...for that" "$(cat "$tmp/out")" "* $text"; done
    [ "$(grep -c '^\* ' "$tmp/out")" = $# ] && [ "$(sed -n 's/^NOT READY:$/yes/p' "$tmp/out")" = yes ] || bad "  ...for something else: $(cat "$tmp/out")"
}
# genesis P1 P2 P3: three nodes without a block yet, with so many peers. One without any has just started.
genesis() {
    local n p; now=$(date +%s)
    for n in 1 2 3; do p=${!n}; status $n "{'height': 0, 'tip_time': -10**7, 'peers': $p$([ "$p" != 0 ] || echo ", 'no_peers_since': $((now - 60))")}"; done
}
printf '127.1.0.1\n127.2.0.1 # seed2\n127.3.0.1\n' > "$allowed"
start 3 page; genesis 2 2 2; ready "before the first block, each with the other two as peers"
genesis 0 0 0; clean; quiet "all three alone since a minute ago: the hourly check has nothing to say"
not_ready "  ...but the trial isn't ready" "seed1 has 0 peer(s): it isn't connected to both other nodes" "seed2 has 0 peer(s)" "seed3 has 0 peer(s)"
genesis 1 2 1; not_ready "one pair not connected" "seed1 has 1 peer(s)" "seed3 has 1 peer(s)"
genesis 3 2 2; not_ready "somebody else connected" "seed1 has 3 peers: it isn't connected to the other nodes only"
genesis 1 1 2; entries seed1=127.1.0.1 seed2=127.2.0.1 > "$tmp/trial/private-nodes.json"; printf '127.1.0.1\n127.2.0.1\n' > "$allowed"
not_ready "the third node not listed" "the list of nodes has 2, not 3" "seed1 has 1 peer(s)" "seed2 has 1 peer(s)"
entries seed1=127.1.0.1 seed2=127.2.0.1 seed3=127.3.0.1 > "$tmp/trial/private-nodes.json"
refuses "a node that the others may not reach" preflight; contains "  ...is named" "$(cat "$tmp/out")" "NOT READY: seed3: its host is not an address in private-peers.txt"
genesis 2 2 2; printf '127.1.0.1\n127.2.0.1\n127.3.0.1\n127.9.0.1 # a miner\n' > "$allowed"
not_ready "somebody else let in already" "private-peers.txt has an address that isn't one of the nodes'"
printf '127.1.0.1\n127.2.0.1\n127.3.0.1\n' > "$allowed"
# In a list like nodes.json, which is for published nodes, an open port is right.
mv "$tmp/trial/private-nodes.json" "$tmp/array"
echo "{\"alerts\": {\"hours_without_block\": 3, \"disk_percent\": 70}, \"nodes\": $(cat "$tmp/array")}" > "$tmp/trial/private-nodes.json"
tried() { find "$tmp/nodes" -name '*.tried' | wc -l; }
for n in 1 2 3; do start $n; done; rm -f "$tmp/nodes/"*.tried
refuses "a list in the public one's format, of nodes that let anyone in" preflight
contains "  ...is refused for that" "$(cat "$tmp/out")" "NOT READY: not a JSON list of nodes"
[ "$(tried)" = 0 ] && ok "  ...before any node is tried" || bad "  ...after $(tried) nodes were tried"
mv "$tmp/array" "$tmp/trial/private-nodes.json"
not_ready "the same nodes in a private list" "seed1's peer port, TCP 19333, lets strangers in" "seed2's peer port" "seed3's peer port"
[ "$(tried)" = 3 ] && ok "  ...and each was tried" || bad "  ...after $(tried) nodes were tried"
for n in 1 2 3; do start $n page; done
status 2 "{'height': 0, 'time': -240}"; not_ready "a status four minutes old" "seed2's status is 4 min old"
status 2 "{'height': 0, 'time': 240}"; not_ready "a clock four minutes fast" "seed2's clock is 3 min ahead of this computer's"
status 2 "{'height': 0, 'version': '0.1.0-rc.3'}"; not_ready "another release" "the nodes don't run the same release"
status 2 "{'height': 0}" "del s['version']"; not_ready "a status without the release" "seed2's status doesn't say which release it runs"
for v in "del s['version']" "s['version'] = ''" "s['version'] = ' '" "s['version'] = None" "s['version'] = 'unknown'"; do
    for n in 1 2 3; do status $n "{'height': 0}" "$v"; done
    not_ready "all three: $v" "seed1's status doesn't say which release it runs" "seed2's status" "seed3's status"
done
genesis 2 2 2
status 2 "{'height': 0, 'version': '0.1.0-rc.1'}"; not_ready "the first release" "seed2 runs 0.1.0-rc.1, which is too old for the trial" "the nodes don't run the same release"
status 2 "{'id': 9, 'height': 0}"; not_ready "another identity" "seed2's node ID isn't the listed one"
status 2 "{'height': 1}"; not_ready "one node a block ahead" "the nodes don't have the same latest block"
status 2 "{'height': 0, 'chain': ('b', 0)}"; not_ready "another genesis block" "the nodes don't have the same latest block" "The nodes are on different chains at height 0"
stop 2; not_ready "a node down" "seed2's status page, TCP 19335, gives no valid status"
start 2 page; genesis 2 2 2; ready "all well again"
rm "$allowed"; refuses "without the list of who may connect" preflight

for n in 1 2 3; do start $n; done; clean; check=(env -C "$tmp/trial" bash -e run)
refuses "a private list in a public repository" watch
contains "  ...is refused for that" "$(cat "$tmp/out")" "This repository is public"
lacks "  ...and nothing is checked" "$(cat "$tmp/out" "$tmp/calls")" seed
if shown=$(grep -m 3 -e '127\.' -e no-such-host -e localhost "$tmp/shown"); then bad "a host or an address was shown: $shown"
else ok "in all of this, no host and no address was shown ($(wc -l < "$tmp/shown") lines)"; fi
finish
