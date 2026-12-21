sha256sum /opt/bqpcoin/bqpcoin
/opt/bqpcoin/bqpcoin params | sed -n "/^bqpcoin-testnet-1/,/chain id/p"
timedatectl show -p NTPSynchronized
echo "NODE=$NODE passphrase set: ${BQPCOIN_PASSPHRASE:+yes}"
mkdir -p /var/lib/bqpcoin-test /var/lib/bqpcoin-evidence
