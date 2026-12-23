nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --min-chain-work 0 --no-default-seeds >> /var/lib/bqpcoin-evidence/S.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/S.pid
for i in $(seq 60); do grep -q "^node id" /var/lib/bqpcoin-evidence/$NODE.node.log && break; sleep 2; done; grep -m1 "^node id" /var/lib/bqpcoin-evidence/$NODE.node.log
