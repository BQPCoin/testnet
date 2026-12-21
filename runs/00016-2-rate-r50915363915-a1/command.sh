grep -iE "mined|found|block 1 |height 1|accepted" /var/lib/bqpcoin-evidence/A.node.log | tail -5; nproc; uptime; top -bn1 | sed -n "7,12p"
