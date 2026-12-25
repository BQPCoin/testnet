python3 /opt/bqpcoin/evidence.py checkpoint --bin /opt/bqpcoin/bqpcoin --datadir /var/lib/bqpcoin-test --network test --name $NODE --label rejoin --out /var/lib/bqpcoin-evidence/$NODE.checkpoints.jsonl --pid "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)"
echo "mempool $(/opt/bqpcoin/bqpcoin rpc getrawmempool --datadir /var/lib/bqpcoin-test --network test | tr -d ' \n')"
