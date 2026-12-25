pkill -f "evidence[.]py watch"; sleep 2; pgrep -fa "evidence[.]py watch" || echo "no watcher running"
