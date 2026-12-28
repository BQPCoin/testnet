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
server=$1 file=$2
dir=$(dirname "$file")
[ -d "$dir" ] || die "there is no directory $dir"
[ ! -e "$file" ] || die "$file exists already, and stays as it is: give another name"
clone=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
case $(cd "$dir" && pwd -P)/ in
    "$clone"/*) die "$dir is in this repository, where the key could end up in public: give a file somewhere else";;
esac

# Only we can read what mktemp makes. It is beside FILE so that ln can give
# it that name: unlike mv or cp, ln never replaces a file.
new=$(mktemp "$dir/.identity.XXXXXX")
trap 'rm -f "$new"' EXIT
trap 'exit 1' HUP INT TERM
ssh -n "$server" sudo cat /var/lib/bqpcoin/identity.key > "$new" \
    || die "couldn't read the key on $server, so nothing was saved (if sudo wants a password there, use root's login)"
[ "$(wc -c < "$new")" -eq 64 ] || die "what came from $server isn't a key, which has 64 bytes, so nothing was saved"
ln "$new" "$file" || die "couldn't make $file, so nothing was saved"
echo "saved: $file"
