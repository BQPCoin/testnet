# BQPCoin testnet operations

The hosted testnet for [BQPCoin/BQPCoin](https://github.com/BQPCoin/BQPCoin),
on Google Cloud, run entirely from GitHub Actions. It hosts two of the
mainnet launch gates (BQPCoin's docs/LAUNCH.md):

* **The hosted testnet rehearsal**: five nodes (S, A, B, C, D) on the public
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
| `setup/node-startup.sh` | Each VM's boot script: the node user, the build installed after its SHA-256 is checked |
| `ops/lib.sh` | Helpers: hosts, zones, SSH through IAP as the node's user or root |
| `ops/record.sh` | Commits a run's output to the `evidence` branch |
| `.github/workflows/build.yml` | A BQPCoin commit built reproducibly (twice, compared), optionally checked against the draft release's SHA-256, and staged in the bucket |
| `.github/workflows/deploy.yml` | The five VMs created or updated on a staged build; the roster recorded |
| `.github/workflows/run.yml` | One command on one or more hosts, as the node's user, recorded |
| `.github/workflows/collect.yml` | Every host's evidence files collected, optionally with `evidence.py report` run on them |
| `.github/workflows/qualify.yml` | `qualify-block` on a fresh VM of the reference machine type, recorded; the VM deleted afterwards |
| `.github/workflows/teardown.yml` | Every VM deleted |

The testnet workflows share one concurrency group, so runs happen one at a
time, in the order they were started.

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
   * five static addresses;
   * two firewall rules: TCP 19333 from anywhere, SSH from IAP's range only;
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
2. `deploy` with `commit=C`. The roster is recorded under
   `deploy/C/roster.json`.
3. Generate the plan from the roster: `scripts/hosted_plan.py roster.json`
   in BQPCoin. Then follow it step by step with `run`:
   * `hosts`: the host or hosts the plan names;
   * `command`: its commands;
   * `label`: the step.

   After step 1 of the plan, add the node IDs and wallet addresses (from
   the recorded output) to the roster, and generate the plan again.
4. `collect` with the plan's seed-loss report (step 7), and at the end with
   its final report:

   ```
   report_args: A.json B.json C.json D.json --tips *.tips.jsonl --checkpoints *.checkpoints.jsonl --expect C=500000000 --expect-commit C --expect-same partition-cd=rejoin --late-joiner D --hosted --out report.md
   ```

   It must pass. `evidence/LABEL/report.md` is the evidence for the
   release sign-off.
5. `teardown`.

The reference-hardware gate is one run: `build`, then `qualify` with
`commit=C`. The result is recorded under `qualify/`; the run fails unless
the verdict is `PASS`.

### Reading results

Everything lands on the `evidence` branch:

| Path | What |
|---|---|
| `builds/COMMIT/` | The build's `.sha256` and `.buildinfo` |
| `deploy/COMMIT/roster.json` | The hosts' addresses, for `hosted_plan.py` |
| `runs/NNNNN-LABEL/` | The command, and each host's output with its exit status |
| `evidence/LABEL/` | Every host's evidence files, and `report.md` |
| `qualify/COMMIT-MACHINE/` | `qualify.txt`, `qualify.json`, the exit status and the machine's CPU details |

```bash
git fetch origin evidence && git log --oneline FETCH_HEAD | head
```

## What it costs

At list prices, checked before use: an `e2-standard-2` VM is roughly
$0.07 an hour, so five for a two-day rehearsal come to roughly $15–30 with
disks, static addresses and traffic. A half-hour `qualify` run on a
`c3-standard-4` costs a dollar or two. Teardown deletes the VMs; the
static addresses, which cost a little while reserved, stay until removed
(below).

## Security

* **No keys anywhere.** Workflows get short-lived Google credentials from
  GitHub's OIDC token, and only for this repository (pinned by ID) on
  `main`. A pull request, a fork or another repository gets nothing.
* **What the workflows can do:** manage VMs in this one project, SSH to
  them through IAP, and use the bucket. They can't change IAM, networks or
  firewall rules.
* **The VMs' exposure:** port 19333 is open to the internet, as on any
  public testnet node. SSH is reachable only through IAP, and the RPC
  listens on loopback.
* **Wallet passphrases** are random, one per VM, made at first boot, and
  never leave it (mode 0600 in the node user's home).
* **This repository is public**, and so is the `evidence` branch:
  addresses, node IDs, logs and reports. Nothing secret is recorded.

## Removing everything

Teardown deletes the VMs. To remove the rest of what the bootstrap made:
delete the project, or delete its pieces:

```bash
gcloud compute addresses delete bqpcoin-test-s --region us-central1   # and the other four
gcloud compute firewall-rules delete bqpcoin-test-p2p bqpcoin-test-iap-ssh
gcloud storage rm -r gs://PROJECT_ID-testnet
gcloud iam workload-identity-pools delete github --location global
gcloud iam service-accounts delete testnet-ops@PROJECT_ID.iam.gserviceaccount.com
gcloud iam service-accounts delete testnet-node@PROJECT_ID.iam.gserviceaccount.com
```

## A note on "independently run"

BQPCoin's launch runbook asks for the rehearsal on five *independently run*
hosts. Five VMs in five regions, run from one project by one operator,
test the software, the runbook and the evidence chain across real
networks. They don't establish independence between operators. Either the
gate is worded to match (distinct regions and networks, run by the
project), or some hosts are later run by outside operators from the same
plan.
