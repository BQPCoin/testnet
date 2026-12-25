/opt/bqpcoin/bqpcoin rpc stop --datadir /var/lib/bqpcoin-test --network test && while kill -0 "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)" 2>/dev/null; do sleep 1; done; echo "$NODE stopped"
case $NODE in
B) nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --min-chain-work 0 --max-outbound 0 >> /var/lib/bqpcoin-evidence/B.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/B.pid;;
D) nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --min-chain-work 0 --max-outbound 0 --mine-to bqp1fed4e7e63a2572bb029498307de6226464668d3cefd4f33d9d7e9bed26e509303875956c19f0a4bbecfa8f9a00c10bc39a0089f6387765d1748d9965eec94775b0e9ea63 --mine-paused >> /var/lib/bqpcoin-evidence/D.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/D.pid;;
esac
