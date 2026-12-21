#!/usr/bin/env bash
# ops/run-hosts.sh with stub connections: each host's record holds its
# build line, the command's output and exit status, and never the SSH
# client's messages, which go to HOST.ssh.log (kept only if any); a failure
# on one host fails the run. And ssh_key makes the job's key quietly, once.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "run-hosts.sh and the SSH key"
mkdir -p "$tmp/bin"
# Stub connections: A and B print gcloud-style chatter on stderr; C is
# quiet; B's command fails.
cat > "$tmp/bin/on" <<STUB
#!/bin/bash
echo "\$1" >> "$tmp/ran"
case "\$1" in A|B) echo "Uploading public SSH key to OS Login for certificate signing." >&2
                  echo "To increase the performance of the tunnel, consider installing NumPy." >&2;; esac
echo "output of [\$2] on \$1"
[ "\$1" != B ]
STUB
# The metadata read: E's connection fails (exit 255, diagnostics on
# stderr); F has no build or rehearsal files (the read's set -e fails); G
# has an invalid build; the rest are fine.
cat > "$tmp/bin/as_root" <<'STUB'
#!/bin/bash
case "$1" in
  E) echo "ERROR: (gcloud.compute.ssh) [/usr/bin/ssh] exited with return code [255]." >&2; exit 255;;
  F) echo "cat: /opt/bqpcoin/READY: No such file or directory" >&2; exit 1;;
  G) printf 'not-a-commit\n555\n';;
  *) [ "$1" = C ] || echo "Deleted temporary OS Login SSH certificate" >&2
     printf '1111111111111111111111111111111111111111\n555\n';;
esac
STUB
chmod +x "$tmp/bin/"*
runh() { ON="$tmp/bin/on" AS_ROOT="$tmp/bin/as_root" "$root/ops/run-hosts.sh" "$1" 'echo hi' "$tmp/rundir"; }
refuses "a host failing fails the run" runh A,B,C
a=$(cat "$tmp/rundir/A.log")
contains "A's record: the build line" "$a" "build 1111111111111111111111111111111111111111 rehearsal 555"
contains "A's record: the command's output" "$a" "output of [echo hi] on A"
contains "A's record: its exit status" "$a" "exit 0"
lacks "A's record: no SSH client messages" "$a" "OS Login"
lacks "A's record: no tunnel hints" "$a" "NumPy"
contains "A's SSH messages kept beside it" "$(cat "$tmp/rundir/A.ssh.log")" "Uploading public SSH key"
contains "B's failure recorded" "$(cat "$tmp/rundir/B.log")" "exit 1"
[ ! -e "$tmp/rundir/C.ssh.log" ] && ok "a quiet host has no .ssh.log" || bad "C.ssh.log exists"
contains "the command recorded" "$(cat "$tmp/rundir/command.sh")" "echo hi"

# A host whose build and rehearsal can't be read, or aren't valid: its
# command isn't run, its record says why, the others still run, the run
# fails.
rm -rf "$tmp/rundir" "$tmp/ran"
refuses "a failed metadata connection fails the run" runh A,E
contains "E's record: not run, and why" "$(cat "$tmp/rundir/E.log")" "not run: couldn't read the host's build and rehearsal (exit 255"
contains "E's SSH diagnostics kept" "$(cat "$tmp/rundir/E.ssh.log")" "return code [255]"
lacks "E's command never ran" "$(cat "$tmp/ran")" "E"
contains "A still ran" "$(cat "$tmp/ran")" "A"
rm -rf "$tmp/rundir" "$tmp/ran"
refuses "missing build and rehearsal files fail the run" runh F
contains "F's record: not run" "$(cat "$tmp/rundir/F.log")" "not run: couldn't read"
[ ! -e "$tmp/ran" ] && ok "F's command never ran" || bad "F's command ran"
rm -rf "$tmp/rundir" "$tmp/ran"
refuses "an invalid build fails the run" runh G
contains "G's record: not run, invalid" "$(cat "$tmp/rundir/G.log")" "isn't valid"
[ ! -e "$tmp/ran" ] && ok "G's command never ran" || bad "G's command ran"
rm -rf "$tmp/rundir" "$tmp/ran"
check "every host identified and its command passing: the run passes" runh A,C

# ssh_key: quiet, and made once. (Needs ssh-keygen, which CI's runners
# have.)
if ! command -v ssh-keygen >/dev/null; then
    echo "  skipped: ssh_key (no ssh-keygen here)"
    finish
    exit
fi
export HOME="$tmp/home"
mkdir -p "$HOME"
out=$(bash -c ". '$root/ops/lib.sh'; ssh_key" 2>&1)
[ -z "$out" ] && ok "the key is made without output" || bad "ssh_key printed: $out"
[ -f "$HOME/.ssh/google_compute_engine" ] && ok "the key exists" || bad "no key"
before=$(sha256sum "$HOME/.ssh/google_compute_engine")
bash -c ". '$root/ops/lib.sh'; ssh_key"
[ "$before" = "$(sha256sum "$HOME/.ssh/google_compute_engine")" ] && ok "an existing key is kept" || bad "the key was replaced"
finish
