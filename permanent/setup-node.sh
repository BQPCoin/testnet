#!/usr/bin/env bash
# Sets up a node of the permanent testnet on a server of any provider. It
# needs Ubuntu 24.04 with systemd, on x86-64 or ARM64, and nothing of the
# provider's own:
#
#   git clone https://github.com/BQPCoin/testnet && cd testnet
#   sudo permanent/setup-node.sh
#
# It sets up, and nothing else:
# * /usr/local/bin/bqpcoin: the release named below, installed only if its
#   SHAKE256 digest is the one below;
# * the user bqpcoin, and /var/lib/bqpcoin, the node's data directory;
# * bqpcoin.service: the node, started at boot and whenever it ends, with
#   the listed nodes (nodes.py) as seeds. It doesn't mine;
# * bqpcoin-health.timer: every minute, recovers the node from a storage
#   failure and writes its status (permanent/health);
# * bqpcoin-status.service: that status on TCP 19335, for the hourly check, and
#   for nobody who doesn't know the node's ID;
# * a 2 GiB swap file, if the server has less than 2 GiB of memory;
# * where ufw is active, rules that admit TCP 19333 and 19335 from anywhere. A
#   port that already has a rule keeps it: it may admit only some.
#
# Safe to run again. That is also how to update a node, after a change to
# the list of nodes or to the release below. The node is restarted only if
# something of its own changed.
#
# --identity FILE   for a server that replaces another: start with that
#                   node's saved identity.key (-: from standard input), so
#                   the node ID stays the same. README.md, "A node's
#                   identity", has the commands
#
# BQPCOIN_RELEASES overrides where releases are downloaded from, and MEMINFO
# replaces /proc/meminfo (tests).
set -euo pipefail

# The release, and its binaries' digests: SHAKE256, 256 bits
# (openssl dgst -shake256 -xoflen 32 FILE).
version=0.1.0-rc.1
digest_x86_64=9d1f08775bee4303cc9cb954ace0d5fba827758735e51b3c82e883848b998200
digest_aarch64=831d937dee7952e055716b5591cad3f64992c5a9875d56ca2dec37cd6d658a4c

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
releases=${BQPCOIN_RELEASES:-https://github.com/BQPCoin/BQPCoin/releases/download}
bin=/usr/local/bin/bqpcoin
data=/var/lib/bqpcoin
swap=/bqpcoin.swap
die() { echo "setup-node: $*" >&2; exit 1; }

identity=""
while [ $# -gt 0 ]; do
    case $1 in
        --identity) identity=${2:-}; [ "$identity" = - ] || [ -f "$identity" ] || die "--identity needs a file, or - for standard input"; shift 2;;
        *) die "unknown option $1 (there is only --identity FILE)";;
    esac
done

# Everything that can refuse comes before anything is changed.
[ "$(id -u)" = 0 ] || die "run it as root: sudo permanent/setup-node.sh"
# shellcheck source=/dev/null
os=$(. /etc/os-release && echo "$ID $VERSION_ID")
[ "$os" = "ubuntu 24.04" ] || die "this is $os; it needs Ubuntu 24.04"
[ -d /run/systemd/system ] || die "systemd isn't running this machine"
[ ! -e /opt/bqpcoin ] || die "this is a rehearsal VM (/opt/bqpcoin exists); a permanent node needs a server of its own"
arch=$(uname -m)
case $arch in
    x86_64) want=$digest_x86_64;;
    aarch64) want=$digest_aarch64;;
    *) die "there is no release binary for $arch";;
esac
stage=$(mktemp -d)  # root's alone
trap 'rm -rf "$stage"' EXIT
if [ -n "$identity" ]; then
    cat "$identity" > "$stage/identity.key"
    [ "$(stat -c %s "$stage/identity.key")" = 64 ] || die "$identity isn't an identity.key (they have 64 bytes)"
    [ ! -e "$data/identity.key" ] || cmp -s "$stage/identity.key" "$data/identity.key" \
        || die "this node already has another identity, $data/identity.key"
fi
# On every Ubuntu server image but some minimal ones.
for tool in curl openssl python3; do
    command -v "$tool" >/dev/null && continue
    apt-get update -q
    apt-get install -yq --no-install-recommends ca-certificates curl openssl python3
    break
done
seeds=$(python3 "$here/nodes.py" seeds)

digest() { openssl dgst -shake256 -xoflen 32 -r "$1" | cut -d' ' -f1; }
if [ -x "$bin" ] && [ "$(digest "$bin")" = "$want" ]; then
    cp "$bin" "$stage/bqpcoin"
else
    echo "downloading bqpcoin $version ($arch)"
    curl -fsSL --retry 3 --connect-timeout 20 -o "$stage/bqpcoin" "$releases/v$version/bqpcoin-$version-$arch-linux"
    got=$(digest "$stage/bqpcoin")
    [ "$got" = "$want" ] || die "the download isn't bqpcoin $version: its SHAKE256 digest is $got, not $want"
fi

# The node's database keeps up to 1 GiB of pages in memory, and its caches
# need more: without swap, a small server would kill the node for it once
# the chain is long.
kib() { awk -v field="$1:" '$1 == field { print $2 }' "${MEMINFO:-/proc/meminfo}"; }
if [ $(($(kib MemTotal) + $(kib SwapTotal))) -lt 1900000 ] && [ ! -e "$swap" ]; then
    echo "adding 2 GiB of swap ($swap)"
    if (umask 077 && fallocate -l 2G "$swap") && mkswap -q "$swap" && swapon "$swap"; then
        echo "$swap none swap sw 0 0" >> /etc/fstab
    else
        rm -f "$swap"
        echo "setup-node: couldn't add swap; the node may run out of memory once the chain is long" >&2
    fi
fi

id bqpcoin >/dev/null 2>&1 || useradd --system --user-group --home-dir "$data" --shell /usr/sbin/nologin bqpcoin
install -d -o bqpcoin -g bqpcoin -m 700 "$data"

# put MODE FILE DEST: installs FILE as DEST in one step, if it differs.
changed=""
put() {
    if cmp -s "$2" "$3"; then return; fi
    install -D -m "$1" "$2" "$3.new"
    mv -f "$3.new" "$3"
    changed=yes
}
put 755 "$here/health" /usr/local/lib/bqpcoin/health
put 755 "$here/status-page" /usr/local/lib/bqpcoin/status-page
for unit in bqpcoin-health.service bqpcoin-health.timer bqpcoin-status.service; do
    put 644 "$here/$unit" "/etc/systemd/system/$unit"
done
changed=""  # from here on, what the node itself runs with
if [ -n "$identity" ] && [ ! -e "$data/identity.key" ]; then
    install -o bqpcoin -g bqpcoin -m 600 "$stage/identity.key" "$data/identity.key"
    changed=yes
fi
put 755 "$stage/bqpcoin" "$bin"
put 644 "$here/bqpcoin.service" /etc/systemd/system/bqpcoin.service
printf '# Written by permanent/setup-node.sh from the list of nodes (permanent/nodes.py).\nSEEDS="%s"\n' \
    "${seeds:---no-default-seeds}" > "$stage/default"
put 644 "$stage/default" /etc/default/bqpcoin

systemctl daemon-reload
systemctl enable --quiet bqpcoin.service bqpcoin-health.timer bqpcoin-status.service
systemctl restart bqpcoin-health.timer
if [ -n "$changed" ] || ! systemctl is-active --quiet bqpcoin.service; then
    systemctl restart bqpcoin.service
fi
if command -v ufw >/dev/null && rules=$(ufw status) && grep -q '^Status: active' <<<"$rules"; then
    grep -q '^19333' <<<"$rules" || ufw allow 19333/tcp comment 'BQPCoin peers' >/dev/null
    grep -q '^19335' <<<"$rules" || ufw allow 19335/tcp comment 'BQPCoin status page' >/dev/null
fi

# The node is up once it answers its RPC: a new status then has its ID.
rm -f /run/bqpcoin-health/status.json
node_id=""
for _ in $(seq 60); do
    systemctl start bqpcoin-health.service || true
    node_id=$(python3 -c 'import json; print(json.load(open("/run/bqpcoin-health/status.json")).get("node_id", ""))' \
        2>/dev/null || true)
    [ -z "$node_id" ] || break
    sleep 2
done
[ -n "$node_id" ] || die "the node doesn't answer; see: journalctl -u bqpcoin -n 50"
printf '# Written by permanent/setup-node.sh. The status page is for whoever knows this ID.\nNODE_ID=%s\n' \
    "$node_id" > "$stage/status"
put 644 "$stage/status" /etc/default/bqpcoin-status
systemctl restart bqpcoin-status.service
for _ in $(seq 40); do
    if curl -s --max-time 5 -o /dev/null "http://127.0.0.1:19335/$node_id"; then page=yes; break; fi
    sleep 0.5
done
[ -n "${page:-}" ] || die "the status page doesn't answer; see: journalctl -u bqpcoin-status -n 50"
cat <<DONE

bqpcoin $version is running, with $(wc -w <<<"${seeds//--seed/}") seed(s).

Its entry in the list of nodes:
  {"name": "NAME", "host": "THIS_SERVERS_DNS_NAME_OR_IPV4", "port": 19333,
   "node_id": "$node_id"}

Next:
* Until the nodes are published, that entry belongs nowhere public, but in the
  private list: https://github.com/BQPCoin/testnet#the-private-trial
  After that, in nodes.json: https://github.com/BQPCoin/testnet#adding-a-node
* Let TCP 19333 (peers) and 19335 (status page) through the provider's
  firewall, if it has one. In the private trial, 19333 isn't for everyone.
* Save this node's identity, $data/identity.key. Releases will know
  the node by it, and it can't be made again. How to, without showing it:
  https://github.com/BQPCoin/testnet#a-nodes-identity
DONE
