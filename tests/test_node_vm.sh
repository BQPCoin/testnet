#!/usr/bin/env bash
# permanent/setup-node.sh on a stand-in server (this machine, as root; CI
# uses sudo), with the published release: what it installs, a second run, a
# crash, a failed chain store, a wrong download, and an identity saved and
# put on another server as README.md says. Needs openssh-server.
#
# It changes the machine: it creates, then removes, the user bqpcoin, the
# node's services, and the paths below. So it runs only on a disposable
# machine (BQPCOIN_VM_TEST=1, which CI sets), and refuses to start, touching
# nothing, if any of those already exists: everything it removes is then
# something it made.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "a permanent node: setup-node.sh, health, status-page"
if [ "${BQPCOIN_VM_TEST:-}" != 1 ]; then
    echo "  refused: this test changes the machine; run it on a disposable one with BQPCOIN_VM_TEST=1"
    exit 1
fi
if [ "$(id -u)" != 0 ]; then exec sudo -E bash "$0" "$@"; fi
units=(bqpcoin.service bqpcoin-health.service bqpcoin-health.timer bqpcoin-status.service)
paths=(/usr/local/bin/bqpcoin /usr/local/lib/bqpcoin /var/lib/bqpcoin /etc/default/bqpcoin /run/bqpcoin-health
    /bqpcoin.swap "${units[@]/#//etc/systemd/system/}" /etc/systemd/system/bqpcoin.service.d /etc/systemd/system/bqpcoin-health.service.d)
for p in "${paths[@]}" /opt/bqpcoin; do
    if [ -e "$p" ] || [ -L "$p" ]; then
        echo "  refused: $p exists; this test would change or remove it"
        exit 1
    fi
done
if id bqpcoin >/dev/null 2>&1; then echo "  refused: a user bqpcoin exists"; exit 1; fi
cp /etc/fstab "$tmp/fstab"
cleanup_node() {
    if [ "$fails" != 0 ]; then
        echo "  diagnostics:"; journalctl -u 'bqpcoin*' -n 40 --no-pager 2>&1 | sed 's/^/    | /'
    fi
    if [ -e "$tmp/ssh/pid" ]; then kill "$(cat "$tmp/ssh/pid")"; fi
    systemctl disable --now "${units[@]}" 2>/dev/null || true
    swapoff /bqpcoin.swap 2>/dev/null || true
    cmp -s "$tmp/fstab" /etc/fstab || cp "$tmp/fstab" /etc/fstab
    rm -rf "${paths[@]}" "$tmp"
    userdel bqpcoin 2>/dev/null || true
    systemctl daemon-reload
}
trap cleanup_node EXIT
cp -r "$root/permanent" "$tmp/permanent"
setup() { bash "$tmp/permanent/setup-node.sh" "$@"; }
prop() { systemctl show --property "$1" --value bqpcoin.service; }
page() { curl -s --max-time 10 http://127.0.0.1:19335/; }
field() { python3 -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1]))' "$1"; }
# wait_for SECONDS COMMAND...
wait_for() { local n=$1; shift; for _ in $(seq "$n"); do if "$@" >/dev/null 2>&1; then return 0; fi; sleep 1; done; return 1; }

arch=$(uname -m)
version=$(sed -n 's/^version=//p' "$root/permanent/setup-node.sh")
mkdir -p "$tmp/bad/v$version"
echo "not bqpcoin" > "$tmp/bad/v$version/bqpcoin-$version-$arch-linux"
BQPCOIN_RELEASES=file://$tmp/bad refuses "a wrong download is refused" setup
contains "  ...for its digest" "$(cat "$tmp/out")" "its SHAKE256 digest is"
if [ -e /usr/local/bin/bqpcoin ] || [ -e /etc/systemd/system/bqpcoin.service ]; then bad "  ...but something was installed"; else ok "  ...and nothing is installed"; fi

# As on a server with 1 GiB of memory and no swap.
printf 'MemTotal: 980000 kB\nSwapTotal: 0 kB\n' > "$tmp/meminfo"
MEMINFO=$tmp/meminfo check "setup, with the published release" setup
out=$(cat "$tmp/out")
if [ "$(stat -f -c %T /)" = overlayfs ]; then echo "  (no swap checks: this root filesystem can't hold a swap file)"
else
    contains "a small server gets swap" "$(swapon --show=NAME --noheadings)" /bqpcoin.swap
    contains "  ...also after a reboot" "$(cat /etc/fstab)" "/bqpcoin.swap none swap sw 0 0"
    [ "$(stat -c %a /bqpcoin.swap)" = 600 ] && ok "  ...which only root reads" || bad "the swap file's mode is $(stat -c %a /bqpcoin.swap)"
fi
for u in bqpcoin.service bqpcoin-health.timer bqpcoin-status.service; do
    if systemctl is-active --quiet "$u" && systemctl is-enabled --quiet "$u"; then ok "$u runs, and will after a reboot"; else bad "$u: $(systemctl is-active "$u"), $(systemctl is-enabled "$u")"; fi
done
[ "$(stat -c '%U %a' /var/lib/bqpcoin)" = "bqpcoin 700" ] && ok "the node's data is its own" || bad "/var/lib/bqpcoin: $(stat -c '%U %a' /var/lib/bqpcoin)"
[ "$(page | field node)" = ok ] && ok "the status page says ok" || bad "the status page says: $(page)"
[ "$(page | field version)" = "$version" ] && ok "  ...and the version" || bad "version: $(page | field version)"
id=$(page | field node_id)
contains "setup prints the node ID" "$out" "\"node_id\": \"$id\""
[ "$(page | field no_peers_since)" != None ] && ok "a node without peers says since when" || bad "no no_peers_since: $(page)"
check "the hourly check accepts the status page" env PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$tmp/permanent" python3 -c 'import watch; watch.fetch("127.0.0.1")'
check "systemd finds nothing wrong with the units" systemd-analyze verify "${units[@]/#//etc/systemd/system/}"

run=$(prop InvocationID)
check "setup again" setup
[ "$(prop InvocationID)" = "$run" ] && ok "  ...leaves the running node alone" || bad "the node was restarted"
python3 - "$tmp/permanent/nodes.json" "$id" <<'PY'
import json, sys
path, node_id = sys.argv[1:]
d = json.load(open(path))
d['nodes'] = [{'name': 'seed1', 'host': 'seed1.invalid', 'port': 19333, 'node_id': node_id}]
json.dump(d, open(path, 'w'))
PY
check "setup with a node in nodes.json" setup
contains "  ...which becomes a seed" "$(tr '\0' ' ' < "/proc/$(prop MainPID)/cmdline")" "--seed $id@seed1.invalid:19333 "
other=bqp1486cb1ad4651375e84be305d9661797a701f50a8f66b0688e9d9e7dfab43dc01225368b8ea225da23468b10fd8b709614fcb4b62b4797c7016cc8ba789f049767690fe02
echo "[{\"name\": \"seed2\", \"host\": \"seed2.invalid\", \"port\": 19333, \"node_id\": \"$other\"}]" > "$tmp/permanent/private-nodes.json"
check "setup with a private node" setup
contains "  ...which becomes a seed too" "$(tr '\0' ' ' < "/proc/$(prop MainPID)/cmdline")" "--seed $id@seed1.invalid:19333 --seed $other@seed2.invalid:19333 "

run=$(prop InvocationID)
kill -9 "$(prop MainPID)"
restarted() { [ "$(prop InvocationID)" != "$run" ] && systemctl is-active --quiet bqpcoin.service; }
wait_for 20 restarted && ok "a killed node is started again" || bad "the killed node: $(systemctl is-active bqpcoin.service)"

# A node that says what one says when its disk is full, and runs on.
mkdir -p /etc/systemd/system/bqpcoin.service.d /etc/systemd/system/bqpcoin-health.service.d
printf '[Service]\nExecStart=\nExecStart=/bin/sh -c "echo FATAL: chain storage failed: a test; exec sleep 600"\n' > /etc/systemd/system/bqpcoin.service.d/test.conf
printf '[Service]\nEnvironment=BQPCOIN_HEALTH_MIN_UPTIME=4\n' > /etc/systemd/system/bqpcoin-health.service.d/test.conf
systemctl daemon-reload; systemctl restart bqpcoin.service; run=$(prop InvocationID)
systemctl start bqpcoin-health.service
if restarted; then bad "a failed store: restarted at once"; else ok "a failed store: not restarted at once"; fi
[ "$(page | field node)" = "storage failed" ] && ok "  ...the status page says so" || bad "the status page says: $(page)"
rm /etc/systemd/system/bqpcoin.service.d/test.conf; systemctl daemon-reload; sleep 4
systemctl start bqpcoin-health.service
restarted && ok "  ...then restarted" || bad "  ...never restarted"
well() { systemctl start bqpcoin-health.service; [ "$(page | field node)" = ok ]; }
wait_for 15 well && ok "  ...and well" || bad "the status page says: $(page)"
# Another failed store, on a node that is then stopped on purpose.
prop InvocationID | tr -d '\n' > /run/bqpcoin-health/storage-failed
systemctl stop bqpcoin.service; sleep 4; systemctl start bqpcoin-health.service
[ "$(prop ActiveState)" = inactive ] && ok "a node that was stopped isn't restarted" || bad "the stopped node: $(prop ActiveState)"
systemctl start bqpcoin.service

# The identity, saved and put on another server with README.md's own commands
# ("A node's identity"), over SSH. This machine is both servers, $tmp/own is
# the operator's computer, and the login is that of whoever started the test.
login=${SUDO_USER:-root}
mapfile -t steps < <(sed -n "/^### A node's identity/,/^### Joining/p" "$root/README.md" | sed -n '/^```bash/,/^```/{/^```/!p}' \
    | sed "s/USER@\(NEW_\)\?SERVER/$login@server/; s/NAME/seed1/; s#cd testnet#cd $tmp#")
[ ${#steps[@]} = 3 ] && ok "README.md gives three commands" || bad "README.md gives ${#steps[@]} commands, not the three this test runs"
mkdir "$tmp/ssh" "$tmp/bin" "$tmp/own"
[ -d /run/sshd ] || { paths+=(/run/sshd); install -d -m 755 /run/sshd; }
chmod 755 "$tmp" "$tmp/ssh"  # the login's session reads them
for k in host user; do ssh-keygen -q -t ed25519 -N '' -f "$tmp/ssh/$k"; done
printf '%s\n' "ListenAddress 127.0.0.1:19022" "HostKey $tmp/ssh/host" "AuthorizedKeysFile $tmp/ssh/user.pub" "StrictModes no" \
    "PasswordAuthentication no" "UsePAM yes" "PidFile $tmp/ssh/pid" > "$tmp/ssh/sshd_config"
# "server" is that SSH server, and nothing answers at "gone".
printf '%s\n' "Host server" "Port 19022" "Host gone" "Port 19023" "Host *" "HostName 127.0.0.1" "IdentityFile $tmp/ssh/user" "IdentitiesOnly yes" \
    "UserKnownHostsFile $tmp/ssh/known_hosts" "StrictHostKeyChecking accept-new" > "$tmp/ssh/config"
printf '#!/bin/sh\nexec %s -F %s "$@"\n' "$(command -v ssh)" "$tmp/ssh/config" > "$tmp/bin/ssh"; chmod +x "$tmp/bin/ssh"
check "an SSH server, for $login" /usr/sbin/sshd -f "$tmp/ssh/sshd_config"
# own COMMAND: on the operator's computer, in a clone of this repository.
own() { env -C "$root" HOME="$tmp/own" PATH="$tmp/bin:$PATH" bash -c "$1"; }
# step N: README.md's command N.
step() { check "$2: ${steps[$1]}" own "${steps[$1]}"; cat "$tmp/out" >> "$tmp/shown"; }
# unsaved DESCRIPTION COMMAND: it must fail, and change none of the operator's files.
unsaved() {
    local before; before=$(state "$tmp/own")
    refuses "$1: $2" own "$2"; cat "$tmp/out" >> "$tmp/shown"
    [ "$(state "$tmp/own")" = "$before" ] && ok "  ...and changes nothing" || bad "there is now: $(state "$tmp/own")"
}
cp /var/lib/bqpcoin/identity.key "$tmp/original.key"
unsaved "saving it from a server that is down" "${steps[0]/@server/@gone}"
step 0 "saving it, at the second try"
contains "  ...says so" "$(cat "$tmp/out")" "saved: $tmp/own/seed1.identity.key"
cmp -s "$tmp/original.key" "$tmp/own/seed1.identity.key" && ok "  ...and it is the very file" || bad "the saved identity isn't the node's"
[ "$(stat -c %a "$tmp/own/seed1.identity.key")" = 600 ] && ok "  ...which only its owner can read" || bad "its mode is $(stat -c %a "$tmp/own/seed1.identity.key")"
unsaved "saving it again" "${steps[0]}"
unsaved "saving it again from a server that is down" "${steps[0]/@server/@gone}"
step 1 "stopping the old server's node"
[ "$(prop ActiveState)" = inactive ] && ok "  ...it has stopped" || bad "the old node: $(prop ActiveState)"
mv /var/lib/bqpcoin "$tmp/old-server"
step 2 "on a new server"
[ "$(page | field node_id)" = "$id" ] && ok "  ...the node ID is the same" || bad "the node ID is now $(page | field node_id)"
contains "  ...and setup prints it" "$(cat "$tmp/shown")" "\"node_id\": \"$id\""
for form in "base64 -w0" "od -An -v -tx1"; do
    lacks "none of this showed the key (${form%% *})" "$(cat "$tmp/shown"; echo "$out")" "$($form "$tmp/original.key" | tr -d ' \n')"
done

head -c 64 /dev/urandom > "$tmp/other.key"
refuses "another identity isn't put over this one" setup --identity "$tmp/other.key"
cmp -s "$tmp/original.key" /var/lib/bqpcoin/identity.key && ok "  ...which is still there" || bad "identity.key changed"
head -c 88 /dev/urandom > "$tmp/long.key"
refuses "a file that isn't an identity" setup --identity "$tmp/long.key"
rm /var/lib/bqpcoin/identity.key
check "a running node whose identity is replaced" setup --identity "$tmp/other.key"
[ "$(page | field node_id)" != "$id" ] && ok "  ...is restarted with the new one" || bad "it still runs as $id"
finish
