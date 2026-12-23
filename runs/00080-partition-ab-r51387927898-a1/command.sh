python3 /opt/bqpcoin/evidence.py checkpoint --bin /opt/bqpcoin/bqpcoin --datadir /var/lib/bqpcoin-test --network test --name $NODE --label partition-ab --out /var/lib/bqpcoin-evidence/$NODE.checkpoints.jsonl --pid "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)"
echo mempool: $(/opt/bqpcoin/bqpcoin rpc getrawmempool --datadir /var/lib/bqpcoin-test --network test | tr -d " \n")
if [ $NODE = A ]; then /opt/bqpcoin/bqpcoin wallet unspent --datadir /var/lib/bqpcoin-test --network test | grep -i e218784c || echo "no e218784c output"; fi
