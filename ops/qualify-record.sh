#!/usr/bin/env bash
# qualify's Record step: records rec/ (the measurement's files) under
# qualify/COMMIT-MACHINE/RUN/. Fails if there is nothing to record or the
# record can't be written: a qualification is never green without its
# evidence. RECORD overrides the recorder (tests).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
: "${COMMIT:?}" "${MACHINE:?}"
if [ ! -d rec ]; then
    echo "qualify: nothing to record (the measurement didn't finish)" >&2
    exit 1
fi
run_json "$COMMIT" "" Q > rec/run.json
"${RECORD:-$here/ops/record.sh}" rec "qualify/$COMMIT-$MACHINE/$(run_dir qualify)" "qualify-block $COMMIT on $MACHINE"
