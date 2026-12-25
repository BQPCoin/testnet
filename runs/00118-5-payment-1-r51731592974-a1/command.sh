/opt/bqpcoin/bqpcoin wallet unlock --datadir /var/lib/bqpcoin-test --network test
/opt/bqpcoin/bqpcoin send bqp13430e04785924f1ceb32d7f66b9c7a9e3cd5ebd7ef27386e5aad1a5cb28ae827174dd4be7aaea33fa98bbe1235ebda3e8d76aab51e63fc20e1cff7504a7eb34196405fd7 2.0 --fee 10000base --datadir /var/lib/bqpcoin-test --network test
/opt/bqpcoin/bqpcoin rpc getrawmempool --datadir /var/lib/bqpcoin-test --network test
/opt/bqpcoin/bqpcoin rpc setmining true 1 --datadir /var/lib/bqpcoin-test --network test; date -u +%FT%TZ
