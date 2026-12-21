#!/bin/bash
# Runs as root at every boot of a testnet VM (its startup-script metadata),
# and again on each deploy. Idempotent. Instance metadata:
#   node   the host's letter (S, A, B, C, D; Q for the qualification VM)
#   build  gs://BUCKET/builds/COMMIT: the binary and scripts to install
#   run-step, wallet-create  this repository's setup/ scripts of the same
#          names, installed beside it (the operator's command guard, and
#          wallet creation that keeps the seed on the VM)
#   rehearsal  the rehearsal this VM's node belongs to (the deploy run that
#          started it), written to the evidence directory as REHEARSAL
#
# Creates the node's user `bqpcoin`, its data and evidence directories, and
# installs the build under /opt/bqpcoin after checking the binary's SHA-256
# against the build's .sha256. The node's login shell gets NODE, PATH and a
# wallet passphrase (random, made once, kept on the VM only, mode 0600).
# /opt/bqpcoin/READY names the installed commit when done.
set -euo pipefail
md() { curl -fs -H Metadata-Flavor:Google "http://metadata.google.internal/computeMetadata/v1/instance/attributes/$1"; }
node=$(md node)
build=$(md build)

id bqpcoin >/dev/null 2>&1 || useradd -m -s /bin/bash bqpcoin
install -d -o bqpcoin -g bqpcoin -m 700 /var/lib/bqpcoin-test /var/lib/bqpcoin-evidence

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
gcloud storage cp "$build/*" "$stage/" --quiet
want=$(cut -d' ' -f1 "$stage/bqpcoin.sha256")
got=$(sha256sum "$stage/bqpcoin" | cut -d' ' -f1)
if [ "$want" != "$got" ]; then
    echo "node-startup: the binary's SHA-256 $got isn't the build's $want" >&2
    exit 1
fi
install -d -m 755 /opt/bqpcoin
install -m 755 "$stage/bqpcoin" /opt/bqpcoin/bqpcoin
install -m 644 "$stage/evidence.py" "$stage/hosted_plan.py" "$stage/bqpcoin.buildinfo" "$stage/bqpcoin.sha256" /opt/bqpcoin/
for tool in run-step wallet-create; do
    md "$tool" > "$stage/$tool"
    install -m 755 "$stage/$tool" "/opt/bqpcoin/$tool"
done
rehearsal=$(md rehearsal || true)
if [ -n "$rehearsal" ]; then
    echo "$rehearsal" > /var/lib/bqpcoin-evidence/REHEARSAL
    chown bqpcoin:bqpcoin /var/lib/bqpcoin-evidence/REHEARSAL
fi

home=/home/bqpcoin
if [ ! -s "$home/.passphrase" ]; then
    head -c 32 /dev/urandom | base64 > "$stage/passphrase"
    install -m 600 -o bqpcoin -g bqpcoin "$stage/passphrase" "$home/.passphrase"
fi
# Mode and owner enforced on every boot, whatever made the file.
chown bqpcoin:bqpcoin "$home/.passphrase"
chmod 600 "$home/.passphrase"
cat > "$home/.bqpcoin_env" <<ENV
export NODE=$node
export BQPCOIN_PASSPHRASE=\$(cat \$HOME/.passphrase)
export PATH=/opt/bqpcoin:\$PATH
ENV
chown bqpcoin:bqpcoin "$home/.bqpcoin_env"
chmod 600 "$home/.bqpcoin_env"
# Loaded by every login shell of the node's user from /etc/profile, which
# bash reads whatever the user's own dot files are (a ~/.bash_profile, which
# some images' skeletons add, makes bash skip ~/.profile).
# shellcheck disable=SC2016 # expands in the node's shell, not here
printf '%s\n' 'if [ "$(id -un)" = bqpcoin ] && [ -r "$HOME/.bqpcoin_env" ]; then . "$HOME/.bqpcoin_env"; fi' \
    > /etc/profile.d/bqpcoin.sh

sed -n 's/^commit: *//p' /opt/bqpcoin/bqpcoin.buildinfo > /opt/bqpcoin/READY
echo "node-startup: $node ready at $(cat /opt/bqpcoin/READY)"
