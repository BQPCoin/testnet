for i in $(seq 70); do h=$(/opt/bqpcoin/bqpcoin rpc getblockcount --datadir /var/lib/bqpcoin-test --network test); [ "$h" -ge 101 ] && break; sleep 20; done
/opt/bqpcoin/bqpcoin rpc getinfo --datadir /var/lib/bqpcoin-test --network test | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps({k: d.get(k) for k in ('height', 'peers', 'mempool', 'mining_paused', 'mining_blocks_left')}))"
date -u +%FT%TZ
