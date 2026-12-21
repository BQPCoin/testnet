# Shared helpers for the workflows (sourced). Reads testnet.json; needs an
# authenticated gcloud and GCP_PROJECT set.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
config=$here/testnet.json
cfg() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); exec('v=d' + sys.argv[2]); print(v)" "$config" "$1"; }
hosts() { python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))['hosts']))" "$config"; }
vm() { echo "bqpcoin-test-$(echo "$1" | tr '[:upper:]' '[:lower:]')"; }
# The VM of a host letter; Q is the qualification VM.
vmname() { if [ "$1" = Q ]; then echo bqpcoin-qualify; else vm "$1"; fi; }
zone() { if [ "$1" = Q ]; then cfg "['qualify']['zone']"; else cfg "['hosts']['$1']['zone']"; fi; }
region() { local z; z=$(zone "$1"); echo "${z%-*}"; }
# The host letters in a list like "A", "S,A,B,C" or "all".
expand() {
    if [ "$1" = all ]; then hosts; else echo "$1" | tr ',' ' '; fi
}
# The remote command that runs COMMAND as USER's login shell ("root" or
# "bqpcoin"). COMMAND travels base64-encoded and is piped into that shell:
# `sudo -i` re-parses its arguments and leaves `$` unescaped, so a command
# passed as an argument would expand its variables too early.
remote() {
    local user=$1 cmd=$2 b64
    b64=$(printf '%s\n' "$cmd" | base64 -w0)
    echo "echo $b64 | base64 -d | sudo -iu $user bash"
}
ssh_to() {
    local h=$1
    shift
    gcloud compute ssh "$(vmname "$h")" --project "$GCP_PROJECT" --zone "$(zone "$h")" --tunnel-through-iap --quiet \
        --ssh-flag=-oServerAliveInterval=30 --ssh-flag=-oStrictHostKeyChecking=no "$@"
}
# on HOST COMMAND: run COMMAND as the node's user (a login shell, so NODE,
# BQPCOIN_PASSPHRASE and PATH are set), over IAP.
on() { ssh_to "$1" --command "$(remote bqpcoin "$2")"; }
# as_root HOST COMMAND: the same, as root.
as_root() { ssh_to "$1" --command "$(remote root "$2")"; }
