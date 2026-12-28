#!/usr/bin/env bash
# permanent/save-identity.sh, with a stub in place of ssh: what it saves, and
# that nothing that goes wrong changes a backup or leaves a file behind.
# (test_node_vm.sh runs it as README.md says, over SSH.)
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "saving a node's identity"
own=$tmp/own  # the operator's directory
mkdir "$tmp/bin" "$own"
# The stub notes its arguments, runs $tmp/meanwhile if there is one, sends
# $tmp/sent, and exits with the status in $tmp/status.
cat > "$tmp/bin/ssh" <<STUB
#!/bin/sh
echo "\$*" >> "$tmp/calls"
[ ! -e "$tmp/meanwhile" ] || . "$tmp/meanwhile"
cat "$tmp/sent"
exit "\$(cat "$tmp/status")"
STUB
chmod +x "$tmp/bin/ssh"
head -c 64 /dev/urandom > "$tmp/key"
head -c 64 /dev/urandom > "$tmp/another key"
head -c 63 /dev/urandom > "$tmp/63 bytes"
head -c 65 /dev/urandom > "$tmp/65 bytes"
: > "$tmp/nothing"
# ssh_gives FILE STATUS: what the stub does from now on.
ssh_gives() { cp "$tmp/$1" "$tmp/sent"; echo "$2" > "$tmp/status"; }
save() { PATH="$tmp/bin:$PATH" "$root/permanent/save-identity.sh" root@server "$1"; }
# unsaved DESCRIPTION FILE: it must fail, and change none of the operator's files.
unsaved() {
    local before; before=$(state "$own")
    refuses "$1" save "$own/$2"
    [ "$(state "$own")" = "$before" ] && ok "  ...and changes nothing" || bad "there is now: $(state "$own")"
}

umask 022
ssh_gives key 0
check "a key is saved" save "$own/seed1"
contains "  ...it says so" "$(cat "$tmp/out")" "saved: $own/seed1"
cmp -s "$tmp/key" "$own/seed1" && ok "  ...it is the very key" || bad "seed1 isn't the key"
[ "$(stat -c %a "$own/seed1")" = 600 ] && ok "  ...which only its owner can read" || bad "its mode is $(stat -c %a "$own/seed1")"
[ "$(ls -A "$own")" = seed1 ] && ok "  ...and nothing else is left" || bad "left: $(ls -A "$own")"
contains "  ...read as root on the server" "$(cat "$tmp/calls")" "root@server sudo cat /var/lib/bqpcoin/identity.key"
for form in "base64 -w0" "od -An -v -tx1"; do
    lacks "  ...and never shown (${form%% *})" "$(cat "$tmp/out")" "$($form "$tmp/key" | tr -d ' \n')"
done

# In a directory that lets others in by default, whatever the umask is.
if command -v setfacl > /dev/null; then
    mkdir "$tmp/shared"; setfacl -d -m g::rwx,o::rwx "$tmp/shared"
    check "a key is saved where new files are open to all" save "$tmp/shared/seed1"
    [ "$(stat -c %a "$tmp/shared/seed1")" = 600 ] && ok "  ...and only its owner can read it" || bad "its mode is $(stat -c %a "$tmp/shared/seed1")"
else echo "  skipped: a directory with default ACLs (there is no setfacl)"; fi

# Onto a file that is there: a backup, one that others can read, a symlink.
cp "$tmp/key" "$own/older"; chmod 644 "$own/older"; ln -s "$tmp/nowhere" "$own/link"
for f in seed1 older link; do
    ssh_gives "another key" 0; unsaved "saving another key as $f" "$f"
    ssh_gives nothing 255; unsaved "saving as $f from a server that is down" "$f"
done
[ ! -e "$tmp/nowhere" ] && ok "the symlink wasn't followed" || bad "it wrote through the symlink"

# To a new file, when the connection fails, or something else comes.
ssh_gives nothing 255; unsaved "a server that is down" seed2
ssh_gives key 255; unsaved "a connection that fails at the end" seed2
for sent in nothing "63 bytes" "65 bytes"; do ssh_gives "$sent" 0; unsaved "a server that sends $sent" seed2; done
for sig in HUP INT TERM; do
    ssh_gives key 0; echo "kill -$sig \$PPID" > "$tmp/meanwhile"
    unsaved "stopped by SIG$sig" seed2
done
# Something gets the name meanwhile: a file, a directory, a symlink to one or
# to nothing. (Whatever ln were to put in it would then be the wrong path.)
mkdir "$tmp/elsewhere"; others=$(ls -A "$own")
for make in "cp '$tmp/key'" mkdir "ln -s '$tmp/elsewhere'" "ln -s '$tmp/nowhere'"; do
    echo "$make '$own/a name'" > "$tmp/meanwhile"
    ssh_gives "another key" 0; refuses "a name that is taken meanwhile (${make/"$tmp/"/})" save "$own/a name"
    lacks "  ...and says nothing is saved" "$(cat "$tmp/out")" "saved: "
    if [ -f "$own/a name" ]; then cmp -s "$tmp/key" "$own/a name" && ok "  ...the file is left alone" || bad "it was replaced"
    elif [ -d "$own/a name" ]; then [ -z "$(ls -A "$own/a name/")" ] && ok "  ...the directory stays empty" || bad "in it: $(ls -A "$own/a name/")"
    else [ -L "$own/a name" ] && [ ! -e "$tmp/nowhere" ] && ok "  ...the symlink still leads nowhere" || bad "it wrote through the symlink"; fi
    rm -r "${own:?}/a name"
    [ "$(ls -A "$own")" = "$others" ] && ok "  ...and nothing else is left" || bad "left: $(ls -A "$own")"
done
rm "$tmp/meanwhile"
ssh_gives key 0; check "after all that, a retry works" save "$own/seed2"
cmp -s "$tmp/key" "$own/seed2" && ok "  ...it is the very key" || bad "seed2 isn't the key"
# A slash at the end is no part of the name; and FILE may be in the current directory.
check "a name with a slash at its end" save "$own/seed5/"
[ "$(cat "$tmp/out")" = "saved: $own/seed5" ] && ok "  ...is saved without it, and it says so" || bad "it says: $(cat "$tmp/out")"
cd "$own"; check "a name alone" save seed6; cd - > /dev/null
for f in seed5 seed6; do cmp -s "$tmp/key" "$own/$f" && [ "$(stat -c %a "$own/$f")" = 600 ] && ok "  ...$f is the very key, for its owner only" || bad "$f isn't"; done

# Where it can't save, or mustn't, it doesn't even connect.
: > "$tmp/calls"; ln -s "$root/permanent" "$tmp/shortcut"
refuses "in this repository" save "$root/seed4.identity.key"
contains "  ...it says why" "$(cat "$tmp/out")" "is in this repository"
refuses "in this repository, by a symlink" save "$tmp/shortcut/seed4.identity.key"
refuses "in no directory" save "$tmp/none/seed4"
refuses "without a file" env PATH="$tmp/bin:$PATH" "$root/permanent/save-identity.sh" root@server
if [ -s "$tmp/calls" ] || [ -e "$root/seed4.identity.key" ] || [ -e "$root/permanent/seed4.identity.key" ]; then bad "it connected, or saved something"; else ok "nothing was fetched or saved"; fi
finish
