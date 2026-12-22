top -bn1 | head -12; nproc; bqpcoin rpc --network test --datadir /var/lib/bqpcoin-test getinfo; bqpcoin rpc --network test --datadir /var/lib/bqpcoin-test getmininginfo 2>&1 | head -30
