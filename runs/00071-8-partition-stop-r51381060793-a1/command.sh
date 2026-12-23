/opt/bqpcoin/bqpcoin rpc stop --datadir /var/lib/bqpcoin-test --network test && while kill -0 "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)" 2>/dev/null; do sleep 1; done; echo "$NODE stopped"
case $NODE in
B) nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --max-outbound 0 >> /var/lib/bqpcoin-evidence/B.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/B.pid; echo B started;;
D) nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --max-outbound 0 --mine-to bqp12964323ae9a50cd3c3d53ed29c0d4021a2480a395bf16bdc0a347b5f401f6eb92d3209e95fa8bf684a29057f895e5fca80ed3ce1ce6c2da6c0c31b36279b0f9d3e03b8bf --mine-paused >> /var/lib/bqpcoin-evidence/D.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/D.pid; echo D started;;
esac
