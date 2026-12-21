# BQPCoin testnet operations

The hosted testnet for [BQPCoin/BQPCoin](https://github.com/BQPCoin/BQPCoin),
on Google Cloud, run entirely from GitHub Actions. It serves two of the
mainnet launch gates (BQPCoin's docs/LAUNCH.md):

* **An engineering rehearsal for the hosted testnet gate** (not the gate
  itself, which needs independent operators; see the last section): five
  nodes (S, A, B, C, D) on the public
  testnet (`--network test`, its real PoW), one VM per region, run through
  the runbook of BQPCoin's docs/ARCHITECTURE.md §5c, with the commands
  `scripts/hosted_plan.py` writes and the strict `evidence.py report
  --hosted` at the end.
* **Full-block validation on the launch reference hardware**:
  `bqpcoin qualify-block` on a VM of the launch machine type.

Every action is a workflow run on `main`. The workflows reach Google Cloud
through GitHub's OIDC tokens (workload identity federation): no key exists
anywhere, and only workflows of this repository on `main` can act. Each
run records what it did on the **`evidence`** branch, which is how the
operator, human or Claude, reads results.

## Layout

| Path | What |
|---|---|
| `testnet.json` | The hosts and their zones, the machine types, image, Rust toolchain |
| `setup/bootstrap.sh` | The one-time project setup (run by the project's owner) |
| `setup/node-startup.sh` | Each VM's boot script: the node user, the build installed after its SHA-256 is checked, the guard and wallet helper, the rehearsal ID |
| `setup/run-step` | On each VM, every operator command goes through it: it refuses commands that print secrets and redacts secrets from output before it leaves the VM |
| `setup/wallet-create` | Creates the node's wallet and prints only its address; the seed stays on the VM |
| `ops/guard.sh` | Fails a run if any other testnet run is active (exit 1) or the check can't be made (exit 2): one step at a time |
| `ops/collect-check.sh` | `collect`'s precondition: every host on the commit, with the same valid rehearsal ID |
| `ops/safeguard.sh` | The safeguard's work: the testnet's own VMs (by name and zone) past their lease, each re-read before deletion |
| `ops/safeguard-run.sh` | The safeguard's step: records what was deleted, also after a partial failure, then passes the failure on |
| `ops/qualify-record.sh`, `ops/qualify-delete.sh` | `qualify`'s record and delete steps, which fail rather than hide a failure |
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
| `.github/workflows/ci.yml` | On every pull request and push to `main`: lint and the offline tests |

**One step at a time.** Every workflow starts with `ops/guard.sh`, which
fails the run if any other testnet run (of any of these workflows, the
safeguard included) is queued or in progress, or if any of its lookups
fails: an unanswered query never counts as "nothing active". Start each step after the previous one has
finished. Overlapping steps then fail loudly instead of running out of
order. GitHub's own concurrency groups aren't used: they keep only one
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
   * a dedicated network, `bqpcoin-testnet`, with a subnet per region and only two ingress rules: TCP 19333 from anywhere, and SSH from IAP's range only. (Not the default network, whose `default-allow-ssh` rule admits SSH from anywhere.)
   * project-wide OS Login;
   * the workload identity pool `github` with provider `bqpcoin-testnet`, which accepts only this repository's ID, its owner's ID and `refs/heads/main`.

   It's safe to run again.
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

The VM tests (`test_vm.sh`, and half of `test_vm_preflight.sh`) change
the machine: they need root, and create and then remove a user `bqpcoin`,
`/opt/bqpcoin`, two `/var/lib/bqpcoin-*` directories and
`/etc/profile.d/bqpcoin.sh`. They run only with `BQPCOIN_VM_TEST=1` on a
disposable machine; CI sets it on its fresh runners. Without it,
`tests/run.sh` skips them. Even with it, they refuse to start if any of
those paths already exists, so they only ever remove what they made.

Run everything else locally with `tests/run.sh`. The suite covers:
* `setup/bootstrap.sh`: distinct /16s, and a network with another ingress
  rule refused;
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

## What it costs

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
* **The VMs' exposure:** on their own network, port 19333 is open to the
  internet, as on any public testnet node. SSH is reachable only through
  IAP, and the RPC listens on loopback.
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
gcloud compute firewall-rules delete bqpcoin-testnet-p2p bqpcoin-testnet-iap-ssh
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
