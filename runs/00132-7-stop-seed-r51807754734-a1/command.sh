/opt/bqpcoin/bqpcoin rpc stop --datadir /var/lib/bqpcoin-test --network test && while kill -0 "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)" 2>/dev/null; do sleep 1; done; echo "$NODE stopped"
