ls -la /var/lib/bqpcoin-evidence/; for f in /var/lib/bqpcoin-evidence/*.log; do echo "== $f"; tail -25 "$f"; done; ps -o pid,etime,time,pcpu,args -u bqpcoin; uptime
