python3 /opt/bqpcoin/evidence.py checkpoint --bin /opt/bqpcoin/bqpcoin --datadir /var/lib/bqpcoin-test --network test --name $NODE --label payment-1 --out /var/lib/bqpcoin-evidence/$NODE.checkpoints.jsonl --pid "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)"
if [ "$NODE" = C ]; then echo "balance $(/opt/bqpcoin/bqpcoin wallet balance --datadir /var/lib/bqpcoin-test --network test)"; fi
