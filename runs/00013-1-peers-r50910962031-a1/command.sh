/opt/bqpcoin/bqpcoin rpc getinfo --datadir /var/lib/bqpcoin-test --network test | python3 -c "import json,sys; d=json.load(sys.stdin); print({k: d.get(k) for k in (\"height\",\"peers\",\"tip\")})"
