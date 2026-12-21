#!/usr/bin/env bash
# run's work: one command on each host, in order, as the node's user:
#
#   ops/run-hosts.sh HOSTS COMMAND OUTDIR
#
# For each host, OUTDIR/HOST.log holds the host's build and rehearsal, the
# command's output (through run-step, which redacts secrets) and its exit
# status. The SSH client's own messages (gcloud, the IAP tunnel, ssh) go to
# OUTDIR/HOST.ssh.log, kept only if there are any, so they never mix with
# the command's output and a connection error stays visible. Exits 1 if
# any host's command (or connection) failed. ON and AS_ROOT override how a
# host is reached (tests).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
hosts=$1 cmd=$2 out=$3
run_on=${ON:-on} read_root=${AS_ROOT:-as_root}
mkdir -p "$out"
printf '%s\n' "$cmd" > "$out/command.sh"
status=0
for h in $(expand "$hosts"); do
    echo "== $h"
    log=$out/$h.log ssh=$out/$h.ssh.log
    # shellcheck disable=SC2016 # expands on the VM
    "$read_root" "$h" 'echo "build $(cat /opt/bqpcoin/READY) rehearsal $(cat /var/lib/bqpcoin-evidence/REHEARSAL 2>/dev/null)"' \
        > "$log" 2>> "$ssh" || true
    set +e
    "$run_on" "$h" "$cmd" >> "$log" 2>> "$ssh"
    code=$?
    set -e
    echo "exit $code" >> "$log"
    [ -s "$ssh" ] || rm -f "$ssh"
    cat "$log"
    [ -f "$ssh" ] && { echo "-- SSH client messages:"; cat "$ssh"; }
    [ "$code" = 0 ] || status=1
done
exit "$status"
