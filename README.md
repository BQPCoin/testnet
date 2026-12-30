# BQPCoin testnet operations

Two separate things for [BQPCoin/BQPCoin](https://github.com/BQPCoin/BQPCoin):

* **[The permanent testnet](#the-permanent-testnet)** (`permanent/`): nodes
  that stay up, on servers of any provider, for anyone to join the testnet
  through.
* **The hosted rehearsal**, which the rest of this file is about: a testnet
  that lasts two days, on Google Cloud, run entirely from GitHub Actions.

The rehearsal serves two of the mainnet launch gates (BQPCoin's
docs/LAUNCH.md):

* **An engineering rehearsal for the hosted testnet gate** (not the gate
  itself, which needs independent operators; see the last section): five
  nodes (S, A, B, C, D) on the public
  testnet (`--network test`, its real PoW), one VM per region, run through
  the runbook of BQPCoin's docs/ARCHITECTURE.md §5c, with the commands
  `scripts/hosted_plan.py` writes and the strict `evidence.py report
  --hosted` at the end.
* **Full-block validation on the launch reference hardware**:
  `bqpcoin qualify-block` on a VM of the launch machine type.

Every step of the rehearsal is a workflow run on `main`. The workflows
reach Google Cloud through GitHub's OIDC tokens (workload identity
federation): no key exists anywhere, and only workflows of this repository
on `main` can act. Each run records what it did on the **`evidence`**
branch, which is how the operator, human or Claude, reads results.

## The permanent testnet

Its nodes keep the chain and relay it. They don't mine, so blocks come only
from whoever mines on the testnet, elsewhere. None of the rehearsal's
workflows touch them.

### Adding a node

**These steps publish the node and let anyone connect to it.** Until the nodes
are published, follow [the private trial](#the-private-trial) instead.

1. Take a server with Ubuntu 24.04 (x86-64 or ARM64), at least 1 GiB of
   memory and 25 GB of disk, and a public IPv4 address that stays the same.
   Each node needs an address in a different /16, usually by being in
   another region: a node connects to only one node per /16. Don't use the
   rehearsal's Google Cloud project, whose teardown expects no other
   `bqpcoin-` VM.
2. On it:

   ```bash
   git clone https://github.com/BQPCoin/testnet && cd testnet
   sudo permanent/setup-node.sh --public
   ```

   It installs the release it names, after checking its SHAKE256 digest,
   and starts it at boot and whenever it ends. The script's header lists
   everything it sets up. `--public` lets anyone connect to the node. The
   script refuses a new server unless it's told who may connect, and keeps
   that in later runs.
3. Let TCP 19333 (peers) and 19335 (the status page) through the provider's
   firewall, if it has one.
4. Save the node's [identity](#a-nodes-identity).
5. Add the entry it prints to `permanent/nodes.json`, on `main`. `host` can be
   a DNS name with an A record. That's better than an address: it can be
   pointed at another server later. Check the list with `python3
   permanent/nodes.py check`; CI does too.
6. Run `git pull && sudo permanent/setup-node.sh` on every node, so that they
   all have each other as seeds.

### The private trial

Before the nodes are published, they run for two weeks for those who take part
in the trial and for nobody else (step 2 of [BQPCoin's private
trial](https://github.com/BQPCoin/BQPCoin/blob/main/docs/ROADMAP.md#private-trial)).
It starts once `permanent/setup-node.sh` installs `0.1.0-rc.2` or later (its
`version=` line): earlier releases lack what the miner needs.

**Until it ends, the nodes' addresses and node IDs go nowhere public**: not into
`permanent/nodes.json`, a commit, a pull request, an issue, a log or a
screenshot, here or elsewhere. The one list of them is in a private repository
of the operator's, which also runs the hourly check, so that its log and its
issues are private too.

**Only the addresses in one file can connect to the nodes**, from their first
start on: `permanent/private-peers.txt`. On each server, systemd drops every
other packet to and from the node, whatever a firewall lets through. The file
gets the addresses of those who take part, so it goes into no repository, not
even the private one. It stays on your own computer and on the servers, where
git ignores it.

Run everything here on your own computer, in the directory that has your clone
of this repository, `testnet`. USER@SERVER stands for each server in turn, with a
login that is root's or whose `sudo` wants no password.

1. **Say who may connect**: for now, only the three servers. Get them as in
   step 1 of [Adding a node](#adding-a-node), and put their addresses in
   `testnet/permanent/private-peers.txt`, one IPv4 address on a line. (What
   follows a `#` is a comment.)
2. **Set up each server**, and save its node's [identity](#a-nodes-identity)
   under a NAME of its own:

   ```bash
   ssh USER@SERVER git clone https://github.com/BQPCoin/testnet
   scp testnet/permanent/private-peers.txt USER@SERVER:testnet/permanent/
   ssh USER@SERVER "cd testnet && sudo permanent/setup-node.sh"
   testnet/permanent/save-identity.sh USER@SERVER ~/NAME.identity.key
   ```

   Let TCP 19333 and 19335 through the provider's firewall, if it has one. The
   second is the status page, open to all because the hourly check comes from
   GitHub, whose addresses change. It answers only whoever knows the node's ID.
3. **Make the private repository**, under any name (`gh` is GitHub's
   command-line tool):

   ```bash
   gh repo create bqpcoin-trial --private --clone
   mkdir -p bqpcoin-trial/.github/workflows
   cp testnet/permanent/private-watch.yml bqpcoin-trial/.github/workflows/watch.yml
   ```

4. **List the nodes** in `bqpcoin-trial/private-nodes.json`: a JSON list,
   `[{…}, {…}, {…}]`, of the entries that the script printed. `host` is the
   server's address, as in `private-peers.txt`. Check the list, and push it:

   ```bash
   python3 testnet/permanent/nodes.py check bqpcoin-trial/private-nodes.json
   git -C bqpcoin-trial add .
   git -C bqpcoin-trial commit -m "The trial's nodes, and their hourly check"
   git -C bqpcoin-trial push -u origin HEAD
   ```

5. **Give every node that list**, so that they all have each other as seeds:

   ```bash
   scp bqpcoin-trial/private-nodes.json USER@SERVER:testnet/permanent/
   ssh USER@SERVER "cd testnet && git pull && sudo permanent/setup-node.sh"
   ```

6. **Check that all three are connected**, before anyone else is let in:

   ```bash
   python3 testnet/permanent/preflight.py bqpcoin-trial/private-nodes.json
   ```

   It says `ready` once there are three nodes of the same release, on the same
   block, each with the other two as its only peers, and closed to your
   computer. Until then it says what is missing. The hourly check can't tell: it
   doesn't know how many nodes there should be, and gives one without peers half
   an hour to find some.
7. **Run the hourly check once**, in the private repository: Actions → watch →
   Run workflow. Its log must show every node with `node ok`. From then on it
   runs every hour, and [opens an issue
   there](#when-the-hourly-check-opens-an-issue) when something is wrong. That
   is about 750 minutes a month of the account's allowance for private
   repositories, since GitHub [counts each run as a whole
   minute](https://docs.github.com/en/billing/concepts/product-billing/github-actions).
8. **Let in those who take part**: add their addresses to your
   `private-peers.txt`, and give every server the new one. The nodes run on, and
   keep their peers:

   ```bash
   scp testnet/permanent/private-peers.txt USER@SERVER:testnet/permanent/
   ssh USER@SERVER "cd testnet && sudo permanent/setup-node.sh"
   ```

   Then give those people, in private, what this prints, the nodes as `--seed`
   options:

   ```bash
   python3 testnet/permanent/nodes.py seeds bqpcoin-trial/private-nodes.json
   ```

   The rule above is for them too. They start their nodes with `--seeds-only`
   (which excludes `--listen`), as [the miner](#connecting-a-miner) does: a node
   that strangers can connect to tells them the addresses it knows, and so these
   nodes'. A node's log shows its peers' addresses too, so those have to come out
   of it before it goes into a public bug report.
9. **[Connect a miner](#connecting-a-miner).** There are no blocks before that.

**When someone's address changes**, they are shut out until you have replaced it
in `private-peers.txt` and done the first half of step 8 again. If that happens
too often, they need a fixed address of their own, which some VPNs offer. Don't
open the port to everyone instead: whoever finds it by a scan of the internet
could then connect, and learn the other nodes' addresses.

**To end the trial**, once a release has passed the hosted rehearsal: stop the
private repository's check (Actions → watch → Disable workflow). On every server,
delete `private-peers.txt` and `private-nodes.json` in `testnet/permanent/`. Then
publish the nodes by steps 5 and 6 of [Adding a node](#adding-a-node), running
the script with `--public` in step 6. Only that lets everyone in.

### Connecting a miner

Without one there are no blocks. Set it up once the nodes are connected to each
other and let it in ([the private trial](#the-private-trial), steps 6 and 8), on
another machine that stays on (many providers of servers forbid mining). [OPERATING.md](https://github.com/BQPCoin/BQPCoin/blob/main/docs/OPERATING.md)
says how to verify the release and what a node needs. Start one of the same
release as the nodes, with a `--seed` for each of them (`permanent/nodes.py
seeds` prints those):

```bash
bqpcoin node --network test --datadir DIR --seeds-only --seed NODE_ID@HOST:19333
```

While it runs, make its wallet from a second terminal. Back up the seed that
this prints, and note the address:

```bash
bqpcoin wallet create --network test --datadir DIR
```

Then stop the node (Ctrl-C) and start it again with the same options plus
`--mine-to ADDRESS --pause-mining-if-isolated 600`. With `--seeds-only` the
nodes don't pass its address on to others. The pause keeps it from mining a
chain of its own once it has reached none of them for ten minutes. To see
what it has done:

```bash
bqpcoin rpc getmininginfo --network test --datadir DIR
```

In what `getinfo` prints, `peers` is how many of the nodes it's connected to.
It should be all of them.

### A node's identity

`/var/lib/bqpcoin/identity.key` is the node's private key: 64 bytes, which
can't be made again. Releases will know the node by it, and whoever has it
can pose as the node. So copy the file itself, and never display it: a
terminal's history or a recorded session would keep it.

**To save it**, run this on your own computer, in a clone of this repository,
with the server's name and login, and a NAME for the file:

```bash
permanent/save-identity.sh USER@SERVER ~/NAME.identity.key
```

It says `saved` once the whole key is in that file, which only you can read.
If anything goes wrong it leaves no file, and it never changes one that is
already there, so trying again can't cost you a backup. Keep the file on an
encrypted disk, or in a password manager that takes files, and out of this
repository. (If `sudo` on the server wants a password, which this can't give
it, use root's login.)

**To put it on a new server** that replaces the node's old one, stop the old
one first, if it still runs: two nodes can't share an identity. On the new
one, clone this repository, but don't run the script: without `--identity` it
would make a new one. The script has to know who may connect: during [the
private trial](#the-private-trial), put the new address in place of the old one
in both private files, and copy them to the new server. For a published node,
add `--public` to the second command here. Then, again on your own computer:

```bash
ssh USER@SERVER sudo systemctl disable --now bqpcoin
ssh USER@NEW_SERVER "cd testnet && sudo permanent/setup-node.sh --identity -" < ~/NAME.identity.key
```

The second command sets the server up, and prints the same node ID as
before. Point the node's DNS name at the new server. Seeds are looked up
again as needed, so nobody has to change anything. (The trial's lists have the
address itself, so there the other servers, and those who take part, need the
new ones.) Keep the old server, with its node stopped, for the record's TTL and
3 more days before you delete it. Nodes may still connect to its address until
then, and whoever has that next would see theirs. The TTL alone isn't enough: a
DNS cache that can't reach the name's own servers may give out an expired answer
for days. (An ordinary node may try the address for longer still, but it
connects to strangers anyway.)

### Joining

During [the private trial](#the-private-trial) there is nothing to join from
outside. After it, and until a release has these nodes as default seeds, pass
each one in `permanent/nodes.json` to `bqpcoin node --network test` as `--seed
NODE_ID@HOST:19333`.

**The nodes you connect to see your IP address.** An ordinary node also
finds others by itself and connects to them. To connect to these nodes
alone, add `--seeds-only`: then no other node learns your address from
yours, and these don't pass it on. Only a VPN or the like hides it from them
too.

Don't join with `v0.1.0-rc.1`, or replace it if you have. Its nodes announce
a port even if nobody can reach it, so their peers record the address, port
and node ID, and pass them on to others. No option of that release prevents
it ([BQPCoin/BQPCoin#53](https://github.com/BQPCoin/BQPCoin/pull/53)).

### Updating one

For a new release, put its version and the digests of its two binaries
(`openssl dgst -shake256 -xoflen 32 FILE`, once the files match the
release's own checksums) in `permanent/setup-node.sh`. Then run
`git pull && sudo permanent/setup-node.sh` on one node after the other. Who may
connect to a node stays as it is.

### What is public

Everything about the nodes in `permanent/nodes.json`: their addresses and node
IDs, and what the hourly check says of them in its log and its issues. Nothing
about those of [the private trial](#the-private-trial): the check refuses to run
on a private list in a repository that isn't private.

A published node's address can't be secret in any case: whoever connects to the
node sees it, and a scan of the internet can find its open port. In the trial,
that port answers only the listed addresses.

A node's status page, `http://HOST:19335/NODE_ID`, shows whoever knows its ID
the version, height and latest blocks, how many peers it has (not who they are)
or since when it has none, and how full its disk is, in steps of 10%. Any other
request gets no answer, so a scan doesn't tell what runs there. The hourly check
needs that page. It shows a file that is written every minute, and has no
access to the node or its data.

### When the hourly check opens an issue

The `watch` workflow checks every listed node from GitHub: here those of
`nodes.json`, and in [the trial's private repository](#the-private-trial) those
of its list. While something is wrong there is one open issue about it, in the
same repository. It gets a comment when that changes, and is closed when nothing
is wrong. To get it by e-mail, watch that repository (Watch → Custom → Issues).
The two limits, on hours without a block and on disk use (a multiple of 10%),
are in `nodes.json`. GitHub may run the check hours late, and suspends it after
60 days without activity here, as it does the safeguard (below).

| It says | What to do |
|---|---|
| a node is down, or its peer port doesn't answer | Check that the server runs and that its provider's firewall lets TCP 19333 and 19335 in. On it: `systemctl status bqpcoin bqpcoin-status` and `journalctl -u bqpcoin -n 50` |
| a peer port lets strangers in | Only in [the private trial](#the-private-trial): that node isn't keeping to its list. Copy `private-peers.txt` to its server again, and run `sudo permanent/setup-node.sh` there |
| a status page gives no valid status | See what `curl http://HOST:19335/NODE_ID` says. No answer: the same as above, or the node's ID isn't the listed one. A status: it isn't one the check knows, or its latest blocks don't lead up to its tip. `git pull && sudo permanent/setup-node.sh` on the server brings it up to date, and prints the node's ID |
| a disk is at least N% full | Give the server a bigger disk before this one fills. There's another comment at every further 10%. Full blocks take 2.25 GiB a day, so a sudden rise means someone is filling them |
| a node can't store blocks | The disk is full, or failing (`df -h /var/lib/bqpcoin`, `dmesg`). A node on a full disk is restarted by itself, within about ten minutes, once 256 MiB are free |
| a node isn't running, or doesn't answer | On the server: `journalctl -u bqpcoin -n 50` |
| a status is old | On the server: `journalctl -u bqpcoin-health -n 50` and `systemctl status bqpcoin-health.timer` |
| a node ID isn't the listed one | The node lost its `identity.key` and made a new one. On the server, `sudo rm /var/lib/bqpcoin/identity.key`, then put the saved one there as on [a new server](#a-nodes-identity) |
| a node has had no peers for N min | It reaches no other node, nor they it. Check that the others are up, that the server can connect out, and that `git pull && sudo permanent/setup-node.sh` was run on it since they were added to the list. In the private trial, also that all servers have the same `private-peers.txt` |
| a node is behind | Nothing if it was just set up or restarted: it is catching up. Otherwise see its log, and whether its status page shows any peers |
| a chain wasn't compared | The node's status shows too few blocks: run `git pull && sudo permanent/setup-node.sh` on its server |
| the nodes are on different chains | They can't reach each other, or run releases with different rules: compare `peers` and `version` on their status pages |
| no block | Nobody is mining, or no miner reaches the nodes |
| two nodes are in one network | Move one to a server whose address is in another /16 |

## Layout

| Path | What |
|---|---|
| `testnet.json` | The hosts and their zones, the machine types, image, Rust toolchain |
| `permanent/nodes.json`, `permanent/nodes.py` | The permanent testnet's published nodes and the alert limits, and the script that reads and checks them, or the private trial's two lists |
| `permanent/setup-node.sh` | Sets up or updates a permanent node on an Ubuntu 24.04 server, with the systemd units beside it, and enforces who may connect to it |
| `permanent/save-identity.sh` | Run on the operator's own computer: saves a node's private key from its server, never showing it or changing a file that is there |
| `permanent/health`, `permanent/status-page` | On each permanent node: its check of itself, every minute, and the page that shows the result to whoever knows the node's ID |
| `permanent/watch.py` | The hourly check of the permanent nodes, from outside |
| `permanent/private-watch.yml` | The workflow that runs that check in the private trial's own repository |
| `permanent/preflight.py` | Run on the operator's own computer before the private trial: whether its three nodes are connected to each other, and to nobody else |
| `setup/bootstrap.sh` | The one-time project setup (run by the project's owner) |
| `setup/node-startup.sh` | Each VM's boot script: the node user, the build installed after its SHA-256 is checked, the guard and wallet helper, the rehearsal ID |
| `setup/run-step` | On each VM, every operator command goes through it: it refuses commands that print secrets and redacts secrets from output before it leaves the VM |
| `setup/wallet-create` | Creates the node's wallet and prints only its address; the seed stays on the VM |
| `ops/guard.sh` | Fails a run if any other testnet run is active (exit 1) or the check can't be made (exit 2): one step at a time |
| `ops/collect-check.sh` | `collect`'s precondition: every host on the commit, with the same valid rehearsal ID |
| `ops/safeguard.sh` | The safeguard's work: the testnet's own VMs (by name and zone) past their lease, each re-read before deletion |
| `ops/safeguard-run.sh` | The safeguard's step: records what was deleted, also after a partial failure, then passes the failure on |
| `ops/qualify-record.sh`, `ops/qualify-delete.sh` | `qualify`'s record and delete steps, which fail rather than hide a failure |
| `ops/teardown.sh` | `teardown`'s delete step: a lookup that fails is an error, never "already deleted" |
| `ops/expired.py` | Which VMs are past their lease, for the safeguard |
| `tests/` | The offline tests (`tests/run.sh`), run by CI with stubs in place of Google Cloud and GitHub |
| `ops/lib.sh` | Helpers: hosts, zones, SSH through IAP as the node's user or root |
| `ops/record.sh` | Commits a run's output to the `evidence` branch |
| `ops/run-hosts.sh` | `run`'s work: the command on each host, its output apart from the SSH client's messages |
| `.github/workflows/build.yml` | A BQPCoin commit built reproducibly (twice, compared), optionally checked against the draft release's SHA-256, and staged in the bucket |
| `.github/workflows/deploy.yml` | The five VMs created or updated on a staged build; the roster recorded |
| `.github/workflows/run.yml` | One command on one or more hosts, as the node's user, recorded |
| `.github/workflows/collect.yml` | Every host's evidence files collected, optionally with `evidence.py report` run on them |
| `.github/workflows/qualify.yml` | `qualify-block` on a fresh VM of the reference machine type, recorded; the VM deleted afterwards |
| `.github/workflows/teardown.yml` | Every VM deleted |
| `.github/workflows/safeguard.yml` | Every hour: any VM past its 72-hour lease deleted |
| `.github/workflows/watch.yml` | Every hour: the permanent nodes checked, and an issue opened if something is wrong |
| `.github/workflows/ci.yml` | On every pull request and push to `main`: lint and the offline tests |

**One step at a time.** Every workflow of the rehearsal starts with
`ops/guard.sh`, which fails the run if any other testnet run (of any of
these workflows, the safeguard included) is queued or in progress, or if any
of its lookups fails: an unanswered query never counts as "nothing active".
Start each step after the previous one has finished. Overlapping steps then
fail loudly instead of running out of order. GitHub's own concurrency groups aren't used: they keep only one
pending run and cancel the rest, which could drop or reorder steps.

## One-time setup (the project's owner)

1. **Create a GCP project** and link a billing account. A budget alert on
   it is a good idea (Billing → Budgets & alerts); the rehearsal should
   cost tens of dollars (below).
2. **Run the bootstrap** in Cloud Shell, as the project's owner:

   ```bash
   git clone https://github.com/BQPCoin/testnet && cd testnet
   setup/bootstrap.sh PROJECT_ID
   ```

   It enables the APIs and creates exactly this (the script's header
   explains each item):
   * `testnet-ops`, the account the workflows act as: Compute instance admin, OS admin login, IAP tunnel access, acting as `testnet-node`, objects in the bucket;
   * `testnet-node`, the account the VMs run as: reading the bucket, nothing else;
   * the bucket `gs://PROJECT_ID-testnet`, private;
   * five static addresses, each in a different IPv4 /16 (the testnet allows one outbound peer per network group), re-reserved on a collision;
   * a dedicated network, `bqpcoin-testnet`, with a subnet per region and only two ingress rules: TCP 19333 from the five hosts' addresses, and SSH from IAP's range only. (Not the default network, whose `default-allow-ssh` rule admits SSH from anywhere.) Two egress rules let the hosts reach TCP 19333 on each other only. A rehearsal starts from block 0, and must not meet the permanent testnet, whose chain its nodes would take over;
   * project-wide OS Login;
   * the workload identity pool `github` with provider `bqpcoin-testnet`, which accepts only this repository's ID, its owner's ID and `refs/heads/main`.

   It's safe to run again, and has to be when the static addresses were
   deleted: it reserves new ones and puts them in the firewall rules.
3. **Set the four repository variables** it prints (`GCP_PROJECT`,
   `GCP_WIF_PROVIDER`, `GCP_SA`, `GCP_BUCKET`) under Settings → Secrets and
   variables → Actions → Variables. They're identifiers, not secrets.

## Running it

The rehearsal, in order (each step is one workflow run; `C` is the
candidate commit, docs/LAUNCH.md):

1. `build` with `commit=C` and `expect_sha256` from C's draft release's
   SHA256SUMS. The hosts then run byte for byte the release's binary.
2. `deploy` with `commit=C` and `fresh=true`. That starts a new rehearsal:
   * it stops any node, and deletes each host's chain, wallet and evidence;
   * every VM gets the deploy's run ID as its rehearsal ID.

   The roster is recorded under `deploy/C/…/roster.json`. Without
   `fresh`, a deploy keeps the VMs' rehearsal and refuses to change the
   build under a running node.
3. Generate the plan from the roster: `scripts/hosted_plan.py roster.json`
   in BQPCoin. Then follow it step by step with `run`:
   * `hosts`: the host or hosts the plan names;
   * `command`: its commands;
   * `label`: the step.

   Where the plan says `wallet create`, run `wallet-create` with the same
   arguments: it prints only the address. `run-step` refuses `wallet
   create`, `wallet seed`, `keygen` and the RPC methods that return
   secrets, and redacts any secret from every output before it leaves the
   VM. After step 1 of the plan, add the node IDs and wallet addresses
   (from the recorded output) to the roster, and generate the plan again.
4. `collect` with `commit=C`: once with the plan's seed-loss report
   (step 7), and at the end with its final report. Every host must run C
   and belong to one rehearsal, or nothing is collected. Each collection
   is a new directory, so files from an earlier one never mix in. The
   final report's arguments:

   ```
   report_args: A.json B.json C.json D.json --tips *.tips.jsonl --checkpoints *.checkpoints.jsonl --expect C=500000000 --expect-commit C --expect-same partition-cd=rejoin --late-joiner D --hosted --out report.md
   ```

   It must pass. Its record (`evidence/…-LABEL-r…/report.md`, with
   `run.json` naming C, the rehearsal and the run) is the evidence for the
   release sign-off.
5. `teardown`.

The reference-hardware gate is one run: `build`, then `qualify` with
`commit=C`. The result is recorded under `qualify/`. The VM is deleted
whatever happens, and its deletion checked. The run fails unless the
results were recorded, the VM is gone and the verdict is `PASS`.

### Reading results

Everything lands on the `evidence` branch. Records are never replaced:
each is a directory named by run number, label, run ID and attempt
(`NNNNN-LABEL-rRUN-aATTEMPT`), with a `run.json` saying what produced it.
Writing an existing directory fails.

| Path | What |
|---|---|
| `builds/COMMIT/…/` | The build's `.sha256` and `.buildinfo` |
| `deploy/COMMIT/…/roster.json` | The hosts' addresses, for `hosted_plan.py` |
| `runs/…/` | The command, and each host's build, rehearsal, output and exit status (`HOST.log`); the SSH client's own messages, if any, apart in `HOST.ssh.log` |
| `evidence/…/` | Every host's evidence files, and `report.md` |
| `qualify/COMMIT-MACHINE/…/` | `qualify.txt`, `qualify.json`, the exit status and the machine's CPU details |

```bash
git fetch origin evidence && git log --oneline FETCH_HEAD | head
```

## The 72-hour safeguard

Every VM carries a `bqpcoin-lease` label: when it expires, in Unix
seconds.
* `deploy` sets it to `lease_hours` (72, in `testnet.json`) from now, on
  every run, so a rehearsal that needs longer renews it by deploying again
  (without `fresh`).
* `qualify` gives its VM 6 hours.

The `safeguard` workflow runs every hour, from GitHub's schedule. It
deletes the testnet's own VMs that are past their lease, or, without a
valid lease, more than 72 hours after they were created. The testnet's own
means the five hosts and `bqpcoin-qualify`, each by name *and* its
configured zone: Compute Engine allows one name in several zones, and a
same-named VM elsewhere isn't the testnet's.
* **Coordinated:** it skips the hour while another testnet run is active,
  and the other workflows won't start while it runs.
* **Rechecked:** each candidate is read again just before deletion, and
  kept if its lease was renewed or it was replaced by a new instance
  meanwhile.

It records what it deleted under `safeguard/`. It fails if a lookup or a
deletion fails, or a deleted VM is still there. Deletions confirmed before
such a failure are still recorded, with a `status` file saying the run was
partial.

Until the repository variables it signs in with are set (`GCP_PROJECT`,
`GCP_WIF_PROVIDER`, `GCP_SA`; setup, step 3), the scheduled run is skipped
rather than failed. A manual dispatch always runs, and fails visibly before
setup. GitHub suspends scheduled workflows in a
public repository after 60 days without activity; a push re-enables them.

## Tests

`tests/run.sh` runs everything that can be checked without Google Cloud,
with stubs in its place. CI runs it on every pull request, with actionlint
and shellcheck.

The VM tests (`test_vm.sh`, `test_node_vm.sh`, and half of
`test_vm_preflight.sh`) change the machine: they need root, and create and
then remove a user `bqpcoin`, `/opt/bqpcoin`, two `/var/lib/bqpcoin-*`
directories and `/etc/profile.d/bqpcoin.sh`, or a permanent node with its
services. `test_node_vm.sh` also makes the network namespaces `trial0` to
`trial3`, and needs `openssh-server`. They run only with `BQPCOIN_VM_TEST=1` on
a disposable machine; CI sets it on its fresh runners. Without it,
`tests/run.sh` skips them. Even with it, they refuse to start if any of
those paths already exists, so they only ever remove what they made.

Run everything else locally with `tests/run.sh`. The suite covers:
* `setup/bootstrap.sh`: distinct /16s, the peer port open between the hosts
  only (an older rule that let anyone in is narrowed), and a network with
  another ingress rule refused;
* a permanent node, set up for real on a stand-in server with the published
  release: a wrong download refused, a second run that changes nothing, a
  killed node and one whose chain store failed (both restarted), one that
  was stopped (left alone), and its identity saved and put on a new server
  over SSH, by the commands given above;
* who may connect to that node: a new server refused until it is told, a
  stranger who tries during the whole first setup and is never let in, a
  changed list that takes effect without a restart, an update that keeps
  the choice, and no rule in ufw for everyone without `--public`;
* the private trial: three real nodes, each on a network of its own, that find
  each other by a made-up private list while `nodes.json` has none; and its
  hourly check, run as its workflow does, which refuses that list in a public
  repository;
* what a node says of itself: blocks that lead up to its tip, also when it
  changes chains between two questions, its disk use in steps of 10%, and
  since when it has had no peers;
* the hourly check, against stand-in nodes: each problem it knows, no alarm
  for ordinary differences between nodes, a status without the node's latest
  blocks (which never counts as agreement), one issue that is commented on
  only when something changes, and nothing from a status page repeated
  unchecked;
* the check before the trial, against the same: `ready` only for three nodes
  connected to each other and to nobody else, a sentence for each thing that
  is missing, and a list for published nodes refused before any is tried;
* the teardown: a failed lookup tried again and then an error, and one VM's
  failure not sparing the others;
* the VM, on a stand-in run as root: the boot script, the command
  transport, `run-step`'s refusals and redaction (a synthetic seed and the
  passphrase never leave the VM, however printed), `wallet-create`, and a
  tampered binary refused;
* the guard: another run active, one failed lookup, a full outage;
* the recorder, from a checkout with files of its own: the first tree is
  exactly the first record; records are immutable; a failing commit (a
  pre-commit hook) fails `qualify`'s record step and pushes nothing;
* `qualify`: a failure to record, a failing deletion, a VM still there
  after deleting, and a failed lookup before deleting or while verifying
  each fail the step;
* `collect`'s precondition: a missing rehearsal ID on the first, a later
  or every host, two rehearsals, another build, a malformed ID;
* the safeguard:
  * its lease rule;
  * only the configured zone's VM of a name;
  * a lease renewed or a VM replaced between listing and deletion (both kept);
  * a busy testnet (skipped), a failed check or listing (failed);
  * a partial run, which fails and still records the deletion it made;
* the VM tests' own preflight, which refuses, without touching it, a path
  that already exists (a sentinel file and a dangling symlink survive);
* the recorder leaving the developer's git identity as it was.

## What the rehearsal costs

At list prices, checked before use: an `e2-standard-2` VM is roughly
$0.07 an hour, so five for a two-day rehearsal come to roughly $15–30 with
disks, static addresses and traffic. A half-hour `qualify` run on a
`c3-standard-4` costs a dollar or two. The safeguard bounds a forgotten VM
to its lease (72 hours, a few dollars). Teardown deletes the VMs; the
static addresses, which cost a little while reserved, stay until removed
(below).

## Security

* **No keys anywhere.** Workflows get short-lived Google credentials from
  GitHub's OIDC token, and only for this repository (pinned by ID) on
  `main`. A pull request, a fork or another repository gets nothing.
* **What the workflows can do:** manage VMs in this one project, SSH to
  them through IAP, and use the bucket. They can't change IAM, networks or
  firewall rules.
* **The VMs' exposure:** port 19333 is open to the other hosts only. SSH is
  reachable only through IAP, and the RPC listens on loopback.
* **Secrets stay on the VMs.** Wallet passphrases are random, one per VM,
  made at first boot. Wallet seeds are kept by `wallet-create`. Both are in
  mode-0600 files in the node user's home. Every operator command runs
  through `run-step`:
  * commands that would print a secret are refused;
  * the values of seed, preimage and passphrase fields, and the VM's own
    passphrase and seed, are redacted before any output reaches GitHub's
    logs or the `evidence` branch.
* **This repository is public**, and so is the `evidence` branch:
  addresses, node IDs, logs and reports. Nothing secret is recorded.

## Removing everything

Teardown deletes the VMs. To remove the rest of what the bootstrap made:
delete the project, or delete its pieces:

```bash
gcloud compute addresses delete bqpcoin-test-s --region us-central1   # and the other four
gcloud compute firewall-rules delete bqpcoin-testnet-p2p bqpcoin-testnet-p2p-out bqpcoin-testnet-p2p-out-else bqpcoin-testnet-iap-ssh
gcloud compute networks subnets delete bqpcoin-testnet-us-central1 --region us-central1   # and the other regions'
gcloud compute networks delete bqpcoin-testnet
gcloud storage rm -r gs://PROJECT_ID-testnet
gcloud iam workload-identity-pools delete github --location global
gcloud iam service-accounts delete testnet-ops@PROJECT_ID.iam.gserviceaccount.com
gcloud iam service-accounts delete testnet-node@PROJECT_ID.iam.gserviceaccount.com
```

## What this rehearsal is, and isn't

Five VMs in five regions, run from one project by one operator, are an
engineering rehearsal. They test the software, the runbook and the
evidence chain across real networks. They don't establish independence
between operators. BQPCoin's launch gate keeps its requirement of five
*independently run* hosts, which this doesn't meet; independent operation
is a separate step, with outside operators following the same plan.
