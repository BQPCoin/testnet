P=$(cat /var/lib/bqpcoin-evidence/$NODE.pid)
if [ -e /proc/$P/exe ]; then echo "running $(sha256sum /proc/$P/exe | cut -c1-64)"; else echo "running none"; fi
echo "installed $(sha256sum /opt/bqpcoin/bqpcoin | cut -c1-64)"
cd /var/lib/bqpcoin-evidence && for f in *; do [ -f "$f" ] && echo "file $f $(wc -c < "$f") $(openssl dgst -sha3-256 -r "$f" | cut -c1-64)"; done; true
