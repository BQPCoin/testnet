sha256sum /opt/bqpcoin/bqpcoin
/opt/bqpcoin/bqpcoin params | sed -n "/^bqpcoin-testnet-1/,/genesis/p"
timedatectl show -p NTPSynchronized
echo "NODE=$NODE passphrase set: ${BQPCOIN_PASSPHRASE:+yes}"
mkdir -p /var/lib/bqpcoin-test /var/lib/bqpcoin-evidence
nohup python3 /opt/bqpcoin/evidence.py watch --bin /opt/bqpcoin/bqpcoin --datadir /var/lib/bqpcoin-test --network test --name $NODE --out /var/lib/bqpcoin-evidence/$NODE.tips.jsonl > /var/lib/bqpcoin-evidence/$NODE.watch.log 2>&1 & W=$!
sleep 3; if kill -0 $W; then echo "watcher running"; else exit 1; fi
