pkill -f "evidence[.]py watch"; sleep 2; pgrep -fa "evidence[.]py watch" || echo "no watcher running"; tail -1 /var/lib/bqpcoin-evidence/$NODE.tips.jsonl | cut -c1-120
