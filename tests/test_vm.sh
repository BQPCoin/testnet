#!/usr/bin/env bash
# On a stand-in VM (this machine, as root; CI uses sudo): node-startup.sh
# with stub metadata and bucket, then everything an operator command goes
# through: the base64 transport, run-step's refusals and redaction, and
# wallet-create. The stub bqpcoin prints a synthetic seed marker.
#
# It changes the machine: it creates, then removes, the user bqpcoin and its
# home, /opt/bqpcoin, /var/lib/bqpcoin-test, /var/lib/bqpcoin-evidence and
# /etc/profile.d/bqpcoin.sh. So it runs only on a disposable machine
# (BQPCOIN_VM_TEST=1, which CI sets), and refuses to start, touching
# nothing, if any of those already exists (a symlink included): everything
# it removes is then something it made.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "VM: node-startup.sh, run-step, wallet-create"
if [ "${BQPCOIN_VM_TEST:-}" != 1 ]; then
    echo "  refused: this test changes the machine; run it on a disposable one with BQPCOIN_VM_TEST=1"
    exit 1
fi
if [ "$(id -u)" != 0 ]; then exec sudo -E bash "$0" "$@"; fi
for p in /opt/bqpcoin /home/bqpcoin /var/lib/bqpcoin-test /var/lib/bqpcoin-evidence /etc/profile.d/bqpcoin.sh; do
    if [ -e "$p" ] || [ -L "$p" ]; then
        echo "  refused: $p exists; this test would change or remove it"
        exit 1
    fi
done
if id bqpcoin >/dev/null 2>&1; then echo "  refused: a user bqpcoin exists"; exit 1; fi
cleanup_vm() {
    if [ "$fails" != 0 ]; then  # what the stand-in looked like, for a failure on another machine
        echo "  diagnostics:"; find /home/bqpcoin /etc/skel -maxdepth 1 -printf "%m %u %p\n" 2>&1 | sed 's/^/    | /'
        sudo -iu bqpcoin bash -c 'echo "shell $0, login $(shopt -q login_shell && echo yes), NODE=${NODE:-}"' 2>&1 | sed 's/^/    | /'
    fi
    userdel -r bqpcoin 2>/dev/null || true
    rm -rf /opt/bqpcoin /var/lib/bqpcoin-test /var/lib/bqpcoin-evidence /etc/profile.d/bqpcoin.sh "$tmp"
}
trap cleanup_vm EXIT
seed=SEEDMARKER0123456789abcdef
mkdir -p "$tmp/bucket" "$tmp/bin"
cat > "$tmp/bucket/bqpcoin" <<STUB
#!/bin/bash
case "\$1 \$2" in
  "wallet create") echo '{"address": "bqp1qqqqfakeaddress", "seed": "$seed"}';;
  *) echo "fake bqpcoin \$*";;
esac
STUB
chmod +x "$tmp/bucket/bqpcoin"
(cd "$tmp/bucket" && echo "$(sha256sum bqpcoin | cut -d' ' -f1)  bqpcoin-0.1.0-x86_64-linux" > bqpcoin.sha256 \
    && printf 'commit: %s\n' 1111111111111111111111111111111111111111 > bqpcoin.buildinfo \
    && touch evidence.py hosted_plan.py)
cat > "$tmp/bin/curl" <<STUB
#!/bin/bash
case "\${@: -1}" in
  */node) echo A;; */build) echo gs://fake/builds/x;; */rehearsal) echo 555;;
  */run-step) cat "$root/setup/run-step";; */wallet-create) cat "$root/setup/wallet-create";;
  *) exit 22;;
esac
STUB
printf '#!/bin/bash\ncp "%s"/bucket/* "$4"\n' "$tmp" > "$tmp/bin/gcloud"
chmod +x "$tmp/bin/"*
startup() { PATH="$tmp/bin:$PATH" bash "$root/setup/node-startup.sh"; }

check "startup installs the build" startup
contains "READY names the commit" "$(cat /opt/bqpcoin/READY)" 1111111111111111111111111111111111111111
contains "REHEARSAL recorded" "$(cat /var/lib/bqpcoin-evidence/REHEARSAL)" 555
perm=$(stat -c %a /var/lib/bqpcoin-test /var/lib/bqpcoin-evidence /home/bqpcoin/.passphrase | sort -u | tr '\n' ' ')
contains "data, evidence and passphrase private" "$perm" "600 700"
pass=$(cat /home/bqpcoin/.passphrase)
check "startup again" startup
[ "$pass" = "$(cat /home/bqpcoin/.passphrase)" ] && ok "the passphrase is kept" || bad "the passphrase changed"

. "$root/ops/lib.sh"
op() { bash -c "$(remote bqpcoin "$1")"; }
out=$(op 'echo "node=$NODE pass=${#BQPCOIN_PASSPHRASE}"; x=$(echo "a b" | tr a-z A-Z); echo "[$x]"; for f in 1 2; do printf "%s;" "$f"; done; echo; echo '"'"'lit $HOME'"'"'')
contains "the node's environment" "$out" "node=A pass=44"
contains "command substitution on the VM" "$out" "[A B]"
contains "variables on the VM" "$out" "1;2;"
contains "single quotes kept" "$out" 'lit $HOME'
contains "as root" "$(bash -c "$(remote root 'whoami')")" root
for c in 'bqpcoin wallet create --datadir d' 'bqpcoin wallet seed' 'bqpcoin keygen --scheme 192s' \
         'bqpcoin rpc dumpseed' 'bqpcoin rpc createwallet x' 'bqpcoin rpc dumppreimages' 'bqpcoin descriptor preimages'; do
    refuses "refused: $c" op "$c"
done
out=$(op 'wallet-create --datadir /var/lib/bqpcoin-test --network test')
contains "wallet-create prints the address" "$out" bqp1qqqqfakeaddress
lacks "wallet-create doesn't print the seed" "$out" "$seed"
out=$(op 'cat ~/.wallet-create.json; echo; echo "text $(cat ~/.wallet-create.json)"; echo "seed: abcdef0123"; echo "p=$BQPCOIN_PASSPHRASE"')
lacks "the seed never leaves the VM, however printed" "$out" "$seed"
lacks "the passphrase never leaves the VM" "$out" "$pass"
contains "seed lines redacted" "$out" "seed: [redacted]"
out=$(op 'echo "tip 0a1b2c height 7"; exit 3' || true)
contains "ordinary output untouched" "$out" "tip 0a1b2c height 7"
refuses "the command's exit status is kept" op 'exit 3'
printf x >> "$tmp/bucket/bqpcoin"
refuses "a tampered binary isn't installed" startup
finish
