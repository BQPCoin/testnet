#!/usr/bin/env bash
# permanent/health against a stand-in node, disk and clock: which blocks it
# lists when the chain changes under it, what it says of the disk, and since
# when the node has had no peers. test_node_vm.sh runs it on a real node.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "health"
# health.py NODE [SECONDS]: runs it once, SECONDS from the start of the test,
# and prints the status it writes. NODE is a dict: calls, the chain that each
# of its answers comes from, as (letter, height), the last for good; peers;
# disk, (used, free) in MiB.
cat > "$tmp/health.py" <<'PY'
import hashlib, importlib.machinery, importlib.util, pathlib, sys, types
permanent, run, start, node, later = sys.argv[1], pathlib.Path(sys.argv[2]), int(sys.argv[3]), eval(sys.argv[4]), int(sys.argv[5])
sys.dont_write_bytecode = True
sys.path.insert(0, permanent)
loader = importlib.machinery.SourceFileLoader('health', permanent + '/health')
health = importlib.util.module_from_spec(importlib.util.spec_from_loader('health', loader))
loader.exec_module(health)
import watch
calls, (used, free) = list(node['calls']), node.get('disk', (40, 60))
tag, raw = b'BQPCOIN/address-checksum/v1', bytes(64)
node_id = 'bqp1' + (raw + hashlib.shake_256(bytes([len(tag)]) + tag + raw).digest(4)).hex()

def rpc(method, *params):
    side, top = calls.pop(0) if len(calls) > 1 else calls[0]
    # The chains part at height 90.
    block = lambda h: hashlib.shake_256(f'{side if h > 90 else "a"}{h}'.encode()).hexdigest(64)
    if method == 'getinfo':
        return {'version': '1', 'build_commit': 'c', 'node_id': node_id, 'height': top, 'tip': block(top),
                'chain_work': '1', 'peers': node.get('peers', 2), 'mempool': 0}
    first, count = params
    return [{'height': h, 'hash': block(h), 'time': start} for h in range(first, min(first + count, top + 1))]

health.RUN = run
health.rpc, health.unit = rpc, lambda prop: ''
health.os = types.SimpleNamespace(statvfs=lambda path: types.SimpleNamespace(
    f_frsize=1 << 20, f_blocks=used + free, f_bfree=free, f_bavail=free))
health.time = types.SimpleNamespace(time=lambda: start + later, sleep=lambda s: None)
health.main()
text = (run / 'status.json').read_text()
status = watch.checked(__import__('json').loads(text))
if 'height' in status:
    recent = status['recent']
    print('blocks', min(map(int, recent)), 'to', max(map(int, recent)), 'of', len(recent),
          'on', 'a' if recent[str(status['height'])] == hashlib.shake_256(f"a{status['height']}".encode()).hexdigest(64) else 'b',
          '- ending at the tip' if recent[str(status['height'])] == status['tip'] else '- NOT ENDING AT THE TIP')
print(text)
PY
begun=$(date +%s); mkdir "$tmp/run"
health() { python3 "$tmp/health.py" "$root/permanent" "$tmp/run" "$begun" "$1" "${2:-0}" 2>&1; }
# says DESCRIPTION NODE TEXT [SECONDS]
says() { contains "$1" "$(health "$2" "${4:-0}")" "$3"; }
says "a node at height 100" "{'calls': [('a', 100)]}" "blocks 89 to 100 of 12 on a - ending at the tip"
says "  ...at height 3" "{'calls': [('a', 3)]}" "blocks 0 to 3 of 4 on a - ending at the tip"
says "  ...at height 0" "{'calls': [('a', 0)]}" "blocks 0 to 0 of 1 on a - ending at the tip"
says "a block found between its two answers" "{'calls': [('a', 100), ('a', 101)]}" "blocks 89 to 100 of 12 on a - ending at the tip"
says "another chain between them: asked again" "{'calls': [('a', 100), ('b', 100)]}" "blocks 89 to 100 of 12 on b - ending at the tip"
says "  ...one with fewer blocks" "{'calls': [('a', 100), ('b', 98)]}" "blocks 87 to 98 of 12 on b - ending at the tip"
says "  ...one with far fewer" "{'calls': [('a', 100), ('b', 80)]}" "blocks 69 to 80 of 12 on a - ending at the tip"
says "answers that never agree: no answer" "{'calls': [('a', 100), ('b', 100)] * 50}" '"node": "no answer"'
lacks "  ...and no height" "$(health "{'calls': [('a', 100), ('b', 100)] * 50}")" height

says "a disk 79.9% full" "{'calls': [('a', 100)], 'disk': (799, 201)}" '"disk_used_percent": 70,'
says "  ...80%" "{'calls': [('a', 100)], 'disk': (800, 200)}" '"disk_used_percent": 80,'
says "  ...with nothing left" "{'calls': [('a', 100)], 'disk': (1000, 0)}" '"disk_used_percent": 100,'
lacks "the free space isn't published" "$(health "{'calls': [('a', 100)], 'disk': (799, 201)}")" free

alone="{'calls': [('a', 100)], 'peers': 0}"
says "no peers: since now" "$alone" "\"no_peers_since\": $((begun + 60))" 60
says "  ...and later, still since then" "$alone" "\"no_peers_since\": $((begun + 60))" 3600
lacks "a peer: no more" "$(health "{'calls': [('a', 100)], 'peers': 1}" 3660)" no_peers_since
says "none again: since then" "$alone" "\"no_peers_since\": $((begun + 3720))" 3720
finish
