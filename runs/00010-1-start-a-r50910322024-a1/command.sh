B=/opt/bqpcoin/bqpcoin; DD='--datadir /var/lib/bqpcoin-test --network test'
ready() { for i in $(seq 60); do $B rpc getinfo $DD >/dev/null 2>&1 && return 0; sleep 2; done; echo 'RPC never came up'; return 1; }
nohup $B node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --seed bqp145c83cc69bcc96b7a9b4bcc9cb1cc8928121cd9b18076f5bd78f943aeb407d97a3c7cb2decd992e272aaccd4b0a25f5de533a89fd4e8854adc404fa80de072b404cd389f@35.239.166.39:19333 >> /var/lib/bqpcoin-evidence/A.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/A.pid
ready || exit 1
grep -m1 '^node id' /var/lib/bqpcoin-evidence/A.node.log
ADDR=$(wallet-create $DD | python3 -c 'import json,sys; print(json.load(sys.stdin)["address"])') || exit 1
echo "wallet address $ADDR"
$B rpc stop $DD && while kill -0 "$(cat /var/lib/bqpcoin-evidence/A.pid)" 2>/dev/null; do sleep 1; done
nohup $B node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --seed bqp145c83cc69bcc96b7a9b4bcc9cb1cc8928121cd9b18076f5bd78f943aeb407d97a3c7cb2decd992e272aaccd4b0a25f5de533a89fd4e8854adc404fa80de072b404cd389f@35.239.166.39:19333 --mine-to $ADDR --mine-paused >> /var/lib/bqpcoin-evidence/A.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/A.pid
ready || exit 1
$B rpc getinfo $DD | python3 -c 'import json,sys; d=json.load(sys.stdin); print({k: d.get(k) for k in ("network","height","peers","build_commit")})'
grep -i 'mining' /var/lib/bqpcoin-evidence/A.node.log | tail -2
