#!/usr/bin/env bash
# qualify's Record and Delete steps (ops/qualify-record.sh and
# ops/qualify-delete.sh), with stubs: a failure to record, or to delete the
# VM, or to confirm it is gone, fails the step; it is never hidden. (A
# commit failing through the real recorder is in test_record.sh.)
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "qualify record and delete"
export COMMIT=1111111111111111111111111111111111111111 MACHINE=c3-standard-4 GCP_PROJECT=p
export GITHUB_RUN_NUMBER=1 GITHUB_RUN_ID=2 GITHUB_RUN_ATTEMPT=1 GITHUB_WORKFLOW=qualify GITHUB_SHA=abc
mkdir -p "$tmp/bin" "$tmp/w"
cd "$tmp/w" || exit 1
printf '#!/bin/bash\nexit 0\n' > "$tmp/bin/record-ok"
printf '#!/bin/bash\necho "push rejected" >&2\nexit 1\n' > "$tmp/bin/record-fails"
chmod +x "$tmp/bin/record-ok" "$tmp/bin/record-fails"
refuses "record: nothing measured fails" env RECORD="$tmp/bin/record-ok" "$root/ops/qualify-record.sh"
mkdir rec
echo 0 > rec/qualify.exit
refuses "record: the recorder failing fails the step" env RECORD="$tmp/bin/record-fails" "$root/ops/qualify-record.sh"
check "record: recorded" env RECORD="$tmp/bin/record-ok" "$root/ops/qualify-record.sh"

# A stub gcloud: the VM exists while $tmp/vm exists. DELETE says what
# delete does (ok: removes it; fails: errors; lies: succeeds, leaves it).
# LOOKUP_FAILS=N makes the Nth list (1: before deleting, 2: verifying) fail.
cat > "$tmp/bin/gcloud" <<STUB
#!/bin/bash
case " \$* " in
  *" instances list "*)
    n=\$(( \$(cat "$tmp/lookups" 2>/dev/null || echo 0) + 1 )); echo \$n > "$tmp/lookups"
    if [ "\${LOOKUP_FAILS:-0}" = \$n ]; then echo "ERROR: (gcloud) credentials" >&2; exit 1; fi
    if [ -f "$tmp/vm" ]; then echo bqpcoin-qualify; fi;;
  *" instances delete "*)
    case "\$DELETE" in ok) rm -f "$tmp/vm";; fails) echo "permission denied" >&2; exit 1;; lies) exit 0;; esac;;
  *) echo "unexpected: \$*" >&2; exit 2;;
esac
STUB
chmod +x "$tmp/bin/gcloud"
del() { rm -f "$tmp/lookups"; DELETE=$1 LOOKUP_FAILS=${2:-0} PATH="$tmp/bin:$PATH" "$root/ops/qualify-delete.sh"; }
touch "$tmp/vm"; refuses "delete: a failing deletion fails the step" del fails
touch "$tmp/vm"; refuses "delete: a VM still there after deleting fails the step" del lies
touch "$tmp/vm"; refuses "delete: a failed lookup before deleting fails (never 'no VM')" del ok 1
[ -f "$tmp/vm" ] && ok "  ...and nothing was taken for deleted" || bad "  ...the VM vanished"
touch "$tmp/vm"; refuses "delete: a failed lookup while verifying fails" del ok 2
touch "$tmp/vm"; check "delete: deleted and confirmed gone" del ok
rm -f "$tmp/vm"; check "delete: no VM, confirmed" del ok
finish
