B=/opt/bqpcoin/bqpcoin; DD='--datadir /var/lib/bqpcoin-test --network test'
nohup $B node --network test --listen 0.0.0.0:19333 --datadir /var/lib/bqpcoin-test --seed bqp145c83cc69bcc96b7a9b4bcc9cb1cc8928121cd9b18076f5bd78f943aeb407d97a3c7cb2decd992e272aaccd4b0a25f5de533a89fd4e8854adc404fa80de072b404cd389f@35.239.166.39:19333 >> /var/lib/bqpcoin-evidence/C.node.log 2>&1 & echo $! > /var/lib/bqpcoin-evidence/C.pid
for i in $(seq 60); do $B rpc getinfo $DD >/dev/null 2>&1 && break; sleep 2; done
grep -m1 '^node id' /var/lib/bqpcoin-evidence/C.node.log
wallet-create $DD
