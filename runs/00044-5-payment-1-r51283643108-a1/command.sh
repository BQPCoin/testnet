/opt/bqpcoin/bqpcoin wallet unlock --datadir /var/lib/bqpcoin-test --network test
/opt/bqpcoin/bqpcoin send bqp1e706fd8b384ebaecd66df9fa7c4e5303a637bff6b129c5b02d19c4d84fff72eab3e46f3b8aea59e71351b9a9797b6db6daf634535f97f1f96e9d0c059fe9fbd8ad343ef3 2.0 --fee 10000base --datadir /var/lib/bqpcoin-test --network test
/opt/bqpcoin/bqpcoin rpc getrawmempool --datadir /var/lib/bqpcoin-test --network test
/opt/bqpcoin/bqpcoin rpc setmining true 1 --datadir /var/lib/bqpcoin-test --network test; date -u +%FT%TZ
