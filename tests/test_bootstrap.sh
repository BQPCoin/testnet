#!/usr/bin/env bash
# setup/bootstrap.sh with a stub gcloud: addresses get distinct /16s (a
# collision is released and reserved again), the hosts' peer port is open to
# each other only, also where an earlier bootstrap opened it to everyone,
# and a network with another ingress rule is refused.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "bootstrap.sh"
mkdir -p "$tmp/bin" "$tmp/state"
printf '34.10.1.1\n34.10.9.9\n35.20.2.2\n34.140.3.3\n35.229.4.4\n35.244.5.5\n' > "$tmp/ips"
cat > "$tmp/bin/gcloud" <<STUB
#!/bin/bash
args=" \$* "
if [[ \$args == *" projects describe "* ]]; then echo 123456; exit 0; fi
if [[ \$args == *" firewall-rules list "* ]]; then echo "\${EXTRA_RULE:-}"; exit 0; fi
if [[ \$args == *" firewall-rules "* ]]; then
  echo "\$args" >> "$tmp/rules"
  case "\$args" in
    *" describe "*) for r in \${RULES:-}; do [[ \$args == *" describe \$r "* ]] && exit 0; done; exit 1;;
    # As the real one does: these are fixed when a rule is made.
    *" update "*" --action "*|*" update "*" --direction "*|*" update "*" --network "*) echo "unrecognized arguments" >&2; exit 2;;
  esac
  exit 0
fi
if [[ \$args == *" compute addresses "* ]]; then
  name=\$(echo "\$args" | sed -E 's/.* compute addresses (describe|create|delete) ([^ ]+) .*/\2/')
  case "\$args" in
    *" describe "*) [ -f "$tmp/state/\$name" ] || exit 1; cat "$tmp/state/\$name";;
    *" create "*) head -1 "$tmp/ips" > "$tmp/state/\$name"; sed -i 1d "$tmp/ips";;
    *" delete "*) rm -f "$tmp/state/\$name";;
  esac
  exit 0
fi
if [[ \$args == *" describe "* ]]; then exit 1; fi
exit 0
STUB
chmod +x "$tmp/bin/gcloud"
boot() { HOME=$tmp PATH="$tmp/bin:$PATH" bash "$root/setup/bootstrap.sh" my-project; }
check "bootstrap runs" boot
out=$(cat "$tmp/out")
contains "a colliding address is reserved again" "$out" "A 34.10.9.9 shares S's /16: reserving another"
contains "A ends in its own /16" "$out" "A 35.20.2.2"
nets=$(cat "$tmp"/state/* | cut -d. -f1-2 | sort -u | wc -l)
[ "$nets" = 5 ] && ok "five hosts, five /16s" || bad "five hosts, $nets /16s"
contains "the variables are printed" "$out" "GCP_WIF_PROVIDER=projects/123456/locations/global/workloadIdentityPools/github/providers/bqpcoin-testnet"
hosts=34.10.1.1/32,35.20.2.2/32,34.140.3.3/32,35.229.4.4/32,35.244.5.5/32
rules=$(cat "$tmp/rules")
contains "peers in: from the hosts only" "$rules" \
    " create bqpcoin-testnet-p2p --network bqpcoin-testnet --direction INGRESS --action ALLOW --rules tcp:19333 --target-tags bqpcoin-test --source-ranges $hosts "
contains "peers out: to the hosts..." "$rules" \
    " create bqpcoin-testnet-p2p-out --network bqpcoin-testnet --direction EGRESS --action ALLOW --rules tcp:19333 --target-tags bqpcoin-test --destination-ranges $hosts --priority 900 "
contains "  ...and nowhere else" "$rules" \
    " create bqpcoin-testnet-p2p-out-else --network bqpcoin-testnet --direction EGRESS --action DENY --rules tcp:19333 --target-tags bqpcoin-test --destination-ranges 0.0.0.0/0 --priority 1000 "
: > "$tmp/rules"
RULES="bqpcoin-testnet-p2p bqpcoin-testnet-iap-ssh" check "bootstrap runs again on an older setup" boot
contains "  ...and narrows its rule that let anyone in" "$(cat "$tmp/rules")" \
    " update bqpcoin-testnet-p2p --rules tcp:19333 --target-tags bqpcoin-test --source-ranges $hosts "
EXTRA_RULE=default-allow-ssh refuses "a network with another ingress rule is refused" boot
finish
