#!/usr/bin/env bash
# ops/teardown.sh with a stub gcloud: a lookup that fails is tried again,
# and is never taken for "already deleted"; one VM's failure doesn't spare
# the others, and fails the step.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "teardown.sh"
mkdir -p "$tmp/bin" "$tmp/vms"
# $tmp/vms holds a file per VM. FAIL_LOOKUPS: "NAME COUNT", that many of
# NAME's lookups fail. FAIL_DELETE: a VM whose deletion fails.
cat > "$tmp/bin/gcloud" <<STUB
#!/bin/bash
args=" \$* "
case "\$args" in
  *" instances list "*)
    name=\$(sed -nE 's/.* --filter name=([^ ]+) .*/\1/p' <<<"\$args")
    [ -n "\$name" ] || name=all
    read -r bad count <<<"\${FAIL_LOOKUPS:-none 0}"
    if [ "\$name" = "\$bad" ]; then
        echo x >> "$tmp/failed"
        if [ "\$(wc -l < "$tmp/failed")" -le "\$count" ]; then echo "ERROR: 503" >&2; exit 1; fi
    fi
    if [ "\$name" = all ]; then ls "$tmp/vms"; elif [ -e "$tmp/vms/\$name" ]; then echo "\$name"; fi;;
  *" instances delete "*)
    name=\$(sed -E 's/.* instances delete ([^ ]+) .*/\1/' <<<"\$args")
    if [ "\$name" = "\${FAIL_DELETE:-}" ]; then echo "ERROR: 500" >&2; exit 1; fi
    rm "$tmp/vms/\$name";;
  *) echo "unexpected: \$args" >&2; exit 1;;
esac
STUB
chmod +x "$tmp/bin/gcloud"
vms() { rm -f "$tmp/vms"/* "$tmp/failed"; for v in "$@"; do touch "$tmp/vms/bqpcoin-$v"; done; }
left() { find "$tmp/vms" -type f -printf '%f\n' | sort | tr '\n' ' '; }
teardown() { GCP_PROJECT=p RETRY_SECONDS=0 PATH="$tmp/bin:$PATH" bash "$root/ops/teardown.sh"; }

vms test-s test-a test-b test-c test-d qualify
check "every VM is deleted" teardown
[ -z "$(left)" ] && ok "  ...and none is left" || bad "left: $(left)"
check "again, with nothing left" teardown
vms test-s test-a
FAIL_LOOKUPS="bqpcoin-test-s 2" check "two failed lookups: tried again" teardown
[ -z "$(left)" ] && ok "  ...and the VM is deleted" || bad "left: $(left)"
vms test-s test-a
FAIL_LOOKUPS="bqpcoin-test-s 99" refuses "a lookup that keeps failing fails the step" teardown
contains "  ...which names the VM" "$(cat "$tmp/out")" "couldn't look up bqpcoin-test-s"
[ "$(left)" = "bqpcoin-test-s " ] && ok "  ...and still deletes the others" || bad "left: $(left)"
vms
FAIL_LOOKUPS="bqpcoin-test-s 3" refuses "  ...even if nothing is left in the end" teardown
vms test-s test-a
FAIL_DELETE=bqpcoin-test-s refuses "a failed deletion fails the step" teardown
[ "$(left)" = "bqpcoin-test-s " ] && ok "  ...and still deletes the others" || bad "left: $(left)"
vms test-x
refuses "a VM that isn't one of the six fails the step" teardown
contains "  ...which names it" "$(cat "$tmp/out")" "Still there: bqpcoin-test-x"
vms
FAIL_LOOKUPS="all 99" refuses "a failed final check fails the step" teardown
finish
