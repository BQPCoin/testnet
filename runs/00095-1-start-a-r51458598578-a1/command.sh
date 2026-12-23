ready() { for i in $(seq 90); do /opt/bqpcoin/bqpcoin rpc getinfo --datadir /var/lib/bqpcoin-test --network test >/dev/null 2>&1 && return 0; sleep 2; done; echo "RPC never came up"; return 1; }
nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --min-chain-work 0 --seed bqp19ae6118f9db03c3a352a4369b4110a38534e1d0002016656c8e9d73d8c8fad7fe81620f0eaf3d488fbd933f001371045dfa94642d5079b98ac221bc34f103b3736690c35@35.239.166.39:19333 >> /var/lib/bqpcoin-evidence/A.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/A.pid
ready || exit 1
for i in $(seq 60); do grep -q "^node id" /var/lib/bqpcoin-evidence/$NODE.node.log && break; sleep 2; done; grep -m1 "^node id" /var/lib/bqpcoin-evidence/$NODE.node.log
ADDR=$(wallet-create --datadir /var/lib/bqpcoin-test --network test | python3 -c 'import json,sys; print(json.load(sys.stdin)["address"])') || exit 1
echo "wallet address $ADDR"
/opt/bqpcoin/bqpcoin rpc stop --datadir /var/lib/bqpcoin-test --network test && while kill -0 "$(cat /var/lib/bqpcoin-evidence/$NODE.pid)" 2>/dev/null; do sleep 1; done; echo "$NODE stopped"
nohup /opt/bqpcoin/bqpcoin node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --min-chain-work 0 --seed bqp19ae6118f9db03c3a352a4369b4110a38534e1d0002016656c8e9d73d8c8fad7fe81620f0eaf3d488fbd933f001371045dfa94642d5079b98ac221bc34f103b3736690c35@35.239.166.39:19333 --mine-to $ADDR --mine-paused >> /var/lib/bqpcoin-evidence/A.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/A.pid
ready || exit 1
/opt/bqpcoin/bqpcoin rpc getinfo --datadir /var/lib/bqpcoin-test --network test | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps({k: d.get(k) for k in ('network', 'height', 'peers', 'build_commit', 'mining_paused')}))"
