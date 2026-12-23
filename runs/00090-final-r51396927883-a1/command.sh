python3 /opt/bqpcoin/evidence.py checkpoint --bin /opt/bqpcoin/bqpcoin --datadir /var/lib/bqpcoin-test --network test --name $NODE --label final --out /var/lib/bqpcoin-evidence/$NODE.checkpoints.jsonl --pid "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)"
if [ $NODE = C ]; then echo C balance: $(/opt/bqpcoin/bqpcoin wallet balance --datadir /var/lib/bqpcoin-test --network test); fi
python3 /opt/bqpcoin/evidence.py collect --bin /opt/bqpcoin/bqpcoin --datadir /var/lib/bqpcoin-test --network test --name $NODE --out /var/lib/bqpcoin-evidence/$NODE.json --pid "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)"
pkill -f "evidence.py watch"; echo watcher stopped
