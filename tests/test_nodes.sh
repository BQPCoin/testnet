#!/usr/bin/env bash
# permanent/nodes.json as committed, what nodes.py refuses, and the private
# trial's two lists.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "nodes.py"
check "permanent/nodes.json is valid" python3 "$root/permanent/nodes.py" check
# Two real nodes' IDs (made for this test).
id1=bqp1f0c6c58c3003a25cb085d70357ac44057f300f8d3c83ca92f9f7f4602e3e059a9396232d8cd8ddd96ce43d4c038242357f9fb5bc5b5b21f414a978d2696fe2baea2f5433
id2=bqp1486cb1ad4651375e84be305d9661797a701f50a8f66b0688e9d9e7dfab43dc01225368b8ea225da23468b10fd8b709614fcb4b62b4797c7016cc8ba789f049767690fe02
# file ID1 HOST2 PORT2 ID2 [HOURS] [PERCENT]: writes a nodes.json with two nodes.
file() {
    cat > "$tmp/nodes.json" <<JSON
{"alerts": {"hours_without_block": ${5:-3}, "disk_percent": ${6:-70}}, "nodes": [
  {"name": "seed1", "host": "seed1.example.org", "port": 19333, "node_id": "$1"},
  {"name": "seed2", "host": "$2", "port": $3, "node_id": "$4"}]}
JSON
}
nodes() { python3 "$root/permanent/nodes.py" "$1" "$tmp/nodes.json"; }
file "$id1" 192.0.2.7 19444 "$id2"
check "two nodes" nodes check
[ "$(nodes seeds)" = "--seed $id1@seed1.example.org:19333 --seed $id2@192.0.2.7:19444" ] \
    && ok "  ...as --seed options" || bad "seeds: $(nodes seeds)"
file "${id1/f0c6/f0c7}" 192.0.2.7 19333 "$id2"; refuses "a mistyped node ID" nodes check
file "${id1%3}" 192.0.2.7 19333 "$id2"; refuses "a node ID cut short" nodes check
file "$id1" 192.0.2.7 19333 "$id1"; refuses "one node ID twice" nodes check
file "$id1" SEED1.example.org 19333 "$id2"; refuses "one address twice" nodes check
file "$id1" "seed2.example.org --mine" 19333 "$id2"; refuses "a host that is more than a host" nodes check
file "$id1" 192.0.2.7 70000 "$id2"; refuses "an impossible port" nodes check
file "$id1" 192.0.2.7 19333 "$id2" 0; refuses "an alert after no time at all" nodes check
file "$id1" 192.0.2.7 19333 "$id2" 3 75; refuses "a disk limit between two steps of ten percent" nodes check
echo '{"alerts": {"hours_without_block": 3, "disk_percent": 70}, "nodes": [{"name": "seed1"}]}' > "$tmp/nodes.json"
refuses "a node without its host, port and ID" nodes seeds

# The private list, in a copy whose nodes.json has seed1 alone.
mkdir "$tmp/permanent"; cp "$root/permanent/nodes.py" "$tmp/permanent/"
entry() { echo "{\"name\": \"$1\", \"host\": \"$2\", \"port\": 19333, \"node_id\": \"$3\"}"; }
echo "{\"alerts\": {\"hours_without_block\": 3, \"disk_percent\": 70}, \"nodes\": [$(entry seed1 192.0.2.7 "$id1")]}" > "$tmp/permanent/nodes.json"
all() { python3 -B "$tmp/permanent/nodes.py" "$1"; }
one="--seed $id1@192.0.2.7:19333"
two="--seed $id2@hidden.example.org:19333"
[ "$(all seeds)" = "$one" ] && ok "no private list: only the published nodes" || bad "seeds: $(all seeds)"
private=$tmp/permanent/private-nodes.json
echo "[$(entry seed2 hidden.example.org "$id2")]" > "$private"
[ "$(all seeds)" = "$one $two" ] && ok "a private list adds its nodes" || bad "with a private list: $(all seeds)"
[ "$(python3 -B "$tmp/permanent/nodes.py" seeds "$private")" = "$two" ] \
    && ok "  ...and has them alone if it is named" || bad "that list alone: $(python3 -B "$tmp/permanent/nodes.py" seeds "$private")"
# says DESCRIPTION LIST TEXT: LIST is refused for TEXT, beside nodes.json and
# by itself, and isn't quoted.
says() {
    local got file
    echo "$2" > "$private"
    for file in "" "$private"; do
        if got=$(python3 -B "$tmp/permanent/nodes.py" check ${file:+"$file"} 2>&1); then
            # A node in both lists is wrong only where both are read.
            [ -n "$file" ] && [[ $3 == *"another node"* ]] || bad "$1: accepted"
            continue
        fi
        contains "$1${file:+, by itself}" "$got" "$3"
        lacks "  ...without showing it" "$got" hidden
    done
}
says "a private list that isn't JSON" "[$(entry seed2 hidden.example.org "$id2")" "private-nodes.json: Expecting ',' delimiter: line 2 column 1"
says "one of addresses" '["hidden.example.org"]' "private-nodes.json: not a JSON list of nodes"
echo "{\"nodes\": [$(entry seed2 hidden.example.org "$id2")]}" > "$private"
refuses "one that is a whole nodes.json" all check
says "a private node without its ID" '[{"name": "seed2", "host": "hidden.example.org", "port": 19333}]' ": needs exactly name, host, port and node_id"
says "a private node with a mistyped address" "[$(entry seed2 "hidden example.org" "$id2")]" "seed2: host: a DNS name or an IPv4 address"
says "a private node with a mistyped port" "[$(entry seed2 hidden.example.org "$id2" | sed s/19333/19335/)]" "seed2: port: not 19333, which its node listens on"
says "a node in both lists" "[$(entry seed1 hidden.example.org "$id1")]" "seed1: another node has the same name"

# The addresses that may connect to private nodes. A mistake isn't quoted.
peers=$tmp/permanent/private-peers.txt
echo "[$(entry seed2 192.0.2.8 "$id2")]" > "$private"
printf '# the nodes\n192.0.2.7\n  192.0.2.8 # seed2\n\n203.0.113.9\t# a miner\n' > "$peers"
[ "$(all peers | tr '\n' ' ')" = "192.0.2.7 192.0.2.8 203.0.113.9 " ] && ok "the addresses that may connect" || bad "peers: $(all peers)"
check "  ...with a private node among them" all check
for line in 0.0.0.0/0 203.0.113.0/24 any hidden.example.org "192.0.2.8 203.0.113.9" 2001:db8::1 192.0.2.256; do
    printf '192.0.2.8\n%s\n' "$line" > "$peers"
    refuses "not one address: $line" all peers
    contains "  ...it says where" "$(cat "$tmp/out")" "private-peers.txt: line 2 is not one IPv4 address"
    lacks "  ...without showing it" "$(cat "$tmp/out")" "$line"
done
echo "# nobody yet" > "$peers"; refuses "a list of nobody" all peers
echo 192.0.2.7 > "$peers"; refuses "a private node that the others may not reach" all seeds
contains "  ...is named" "$(cat "$tmp/out")" "seed2: its host is not an address in private-peers.txt"
refuses "  ...also in a list by itself" python3 -B "$tmp/permanent/nodes.py" check "$private"
echo "[$(entry seed2 hidden.example.org "$id2")]" > "$private"; refuses "a private node by name, which no firewall can go by" all seeds
rm "$private"; check "the published nodes needn't be in it" all check
for f in private-nodes.json private-peers.txt; do check "git ignores $f" git -C "$root" check-ignore -q "permanent/$f"; done
finish
