grep -v "^height " /var/lib/bqpcoin-evidence/A.node.log | tail -40; echo ==; python3 -c "
import json
for l in open(\"/var/lib/bqpcoin-evidence/A.tips.jsonl\"):
    d=json.loads(l); print({k:d[k] for k in d if k in (\"time\",\"t\",\"height\",\"at\",\"observed\")})
" | tail -32
