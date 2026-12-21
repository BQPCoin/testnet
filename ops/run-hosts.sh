#!/usr/bin/env bash
# run's work: one command on each host, in order, as the node's user:
#
#   ops/run-hosts.sh HOSTS COMMAND OUTDIR
#
# For each host, OUTDIR/HOST.log holds the host's build and rehearsal, the
# command's output (through run-step, which redacts secrets) and its exit
# status. The SSH client's own messages (gcloud, the IAP tunnel, ssh) go to
# OUTDIR/HOST.ssh.log, kept only if there are any, so they never mix with
# the command's output and a connection error stays visible.
#
# Before the command, each host's build and rehearsal ID are read (with
# `set -e` on the VM, so a missing file is a failed read) and validated: a
# 40-hex build and a well-formed ID. If the read fails or a field isn't
# valid, that host's command is not run, its record says why (the SSH
# diagnostics kept beside it), the other hosts still run, and the run
# fails: a record never claims a command ran on an unidentified host.
# Exits 1 if any host's read, connection or command failed. ON and AS_ROOT
# override how a host is reached (tests).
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
    set +e
    meta=$("$read_root" "$h" 'set -e; cat /opt/bqpcoin/READY; cat /var/lib/bqpcoin-evidence/REHEARSAL' 2>> "$ssh")
    read_code=$?
    set -e
    build=$(sed -n 1p <<<"$meta")
    rehearsal=$(sed -n 2p <<<"$meta")
    if [ "$read_code" != 0 ]; then
        echo "not run: couldn't read the host's build and rehearsal (exit $read_code; see $h.ssh.log)" > "$log"
        code=$read_code
    elif ! [[ $build =~ ^[0-9a-f]{40}$ && $rehearsal =~ ^[A-Za-z0-9-]+$ ]]; then
        echo "not run: the host's build ('$build') or rehearsal ('$rehearsal') isn't valid" > "$log"
        code=1
    else
        echo "build $build rehearsal $rehearsal" > "$log"
        set +e
        "$run_on" "$h" "$cmd" >> "$log" 2>> "$ssh"
        code=$?
        set -e
    fi
    echo "exit $code" >> "$log"
    [ -s "$ssh" ] || rm -f "$ssh"
    cat "$log"
    [ -f "$ssh" ] && { echo "-- SSH client messages:"; cat "$ssh"; }
    [ "$code" = 0 ] || status=1
done
exit "$status"
