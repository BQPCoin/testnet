#!/usr/bin/env bash
# Saves a permanent node's identity.key, its private key, to a file on your
# own computer. Run it there, in a clone of this repository:
#
#   permanent/save-identity.sh USER@SERVER FILE
#
# It reads the key over SSH, and never shows it. FILE appears only once the
# whole key is in it, and only you can read it. A FILE that exists already is
# left as it is, whatever happens: it may be the only copy of a key.
set -euo pipefail

die() { echo "save-identity: $*" >&2; exit 1; }

[ $# = 2 ] || die "usage: permanent/save-identity.sh USER@SERVER FILE"
server=$1 dir=$(dirname "$2") name=$(basename "$2")
file=$dir/$name
[ -d "$dir" ] || die "there is no directory $dir"
[ ! -e "$file" ] || die "$file exists already, and stays as it is: give another name"
clone=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
case $(cd "$dir" && pwd -P)/ in
    "$clone"/*) die "$dir is in this repository, where the key could end up in public: give a file somewhere else";;
esac

# The key arrives in a directory of its own beside FILE, under FILE's name, so
# that ln can be told the directory to link it into. Told FILE itself, it would
# put the key inside a directory that has got that name by then. As it is, it
# fails if anything has: unlike mv or cp, it replaces nothing.
new=$(mktemp -d "$dir/.identity.XXXXXX")
trap 'rm -rf "$new"' EXIT
trap 'exit 1' HUP INT TERM
ssh -n "$server" sudo cat /var/lib/bqpcoin/identity.key > "$new/$name" \
    || die "couldn't read the key on $server, so nothing was saved (if sudo wants a password there, use root's login)"
[ "$(wc -c < "$new/$name")" -eq 64 ] || die "what came from $server isn't a key, which has 64 bytes, so nothing was saved"
chmod 600 "$new/$name"  # a umask wouldn't do: a directory's default ACLs override it
ln "$new/$name" "$dir/" || die "couldn't make $file, so nothing was saved"
echo "saved: $file"
