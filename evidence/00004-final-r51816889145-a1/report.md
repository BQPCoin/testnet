# Evidence report: A, B, C, D

## Identity

- ok: names nonempty and distinct: ['A', 'B', 'C', 'D']
- ok: node IDs distinct (one capture per node)
- ok: network the same on every node: `bqpcoin-testnet-1`
- ok: chain_id the same on every node: `d00cc63c139e9c2e291553ad9f4af0f45013f4039ff61e79ffa157e612ed61def570855d8a042e726be654f5939382ef6106e502113c2ddc77f4c68b502c7518`
- ok: network_id the same on every node: `adaf9dd366155f6060ef37852e005dde331487ebf6e74b2bc4fbb008161a92410ff8f09abf80b69c7fba243871f08e7fb16add87099a26a7533db1daed1325c0`
- ok: build_commit the same on every node: `255af57e1b6912955df5a0a2e2b407a462745580`
- ok: version the same on every node: `0.1.0-rc.1`
- ok: every node runs the release candidate's build commit `255af57e1b6912955df5a0a2e2b407a462745580`

## Final state

- ok: one height, tip and UTXO digest: 150 `a357feea72b7ae78…` `1037c89af764edd8…`
- ok: A: headers 0..150, in order, linked, ending at its tip
- ok: B: headers 0..150, in order, linked, ending at its tip
- ok: C: headers 0..150, in order, linked, ending at its tip
- ok: D: headers 0..150, in order, linked, ending at its tip
- ok: headers 0..150 identical on every node

## Targets (recomputed from header timestamps)

| Height | Parent behind schedule | Target | Match |
|---:|---:|---|---|
| 1 | 0 s | `000fffffffffffffffffffffffffffff` | yes |
| 144 | 52490 s | `0025253ffffffffffffffffffffffffd` | yes |
| 150 | 57136 s | `0028045ffffffffffffffffffffffffd` | yes |
- ok: every block's target matches ASERT (150 blocks)

## Wallets

- ok: A: its loaded wallet's balances were recorded
- ok: C: its loaded wallet's balances were recorded
| Node | Confirmed | Spendable | Immature | Reserved | Policy (spendable/locked/needs others/reserved) |
|---|---:|---:|---:|---:|---|
| A | 749500000000 | 254499980000 | 495000020000 | 0 | 0/0/0/0 |
| B | (no wallet) | | | | |
| C | 500000000 | 500000000 | 0 | 0 | 0/0/0/0 |
| D | (no wallet) | | | | |
- ok: A: confirmed = spendable + immature + reserved = balance
- ok: C: confirmed = spendable + immature + reserved = balance
- ok: C: confirmed 500000000, expected 500000000

## Memory and caches

| Node | Peak (VmHWM) | Current (VmRSS) | Verification caches |
|---|---:|---:|---|
| A | 24.9 MiB | 24.9 MiB | {'claims': 0, 'pow': 0, 'signatures': 1} |
| B | 24.5 MiB | 24.4 MiB | {'claims': 0, 'pow': 0, 'signatures': 1} |
| C | 16.9 MiB | 16.9 MiB | {'claims': 0, 'pow': 0, 'signatures': 1} |
| D | 16.4 MiB | 16.3 MiB | {'claims': 0, 'pow': 0, 'signatures': 1} |

## Checkpoints

| Checkpoint | Nodes | Height | Tip | UTXO digest |
|---|---|---:|---|---|
| maturity | A, B, C, S | 100 | `072645c7a23f8996…` | `c79553fdb225d0e0…` |
- ok: maturity: one record per node
- ok: maturity: every node on one height, tip and UTXO digest
- ok: maturity: A recorded the targets the final chain has (blocks 100 and 101)
- ok: maturity: B recorded the targets the final chain has (blocks 100 and 101)
- ok: maturity: C recorded the targets the final chain has (blocks 100 and 101)
- ok: maturity: S recorded the targets the final chain has (blocks 100 and 101)
| late-joiner | A, B, C, D, S | 100 | `072645c7a23f8996…` | `c79553fdb225d0e0…` |
- ok: late-joiner: one record per node
- ok: late-joiner: every node on one height, tip and UTXO digest
- ok: late-joiner: A recorded the targets the final chain has (blocks 100 and 101)
- ok: late-joiner: B recorded the targets the final chain has (blocks 100 and 101)
- ok: late-joiner: C recorded the targets the final chain has (blocks 100 and 101)
- ok: late-joiner: D recorded the targets the final chain has (blocks 100 and 101)
- ok: late-joiner: S recorded the targets the final chain has (blocks 100 and 101)
| payment-1 | A, B, C, D, S | 101 | `2da792448d02aee8…` | `e0cb25e7315943e3…` |
- ok: payment-1: one record per node
- ok: payment-1: every node on one height, tip and UTXO digest
- ok: payment-1: A recorded the targets the final chain has (blocks 101 and 102)
- ok: payment-1: B recorded the targets the final chain has (blocks 101 and 102)
- ok: payment-1: C recorded the targets the final chain has (blocks 101 and 102)
- ok: payment-1: D recorded the targets the final chain has (blocks 101 and 102)
- ok: payment-1: S recorded the targets the final chain has (blocks 101 and 102)
| tip-143 | A, B, C, D, S | 143 | `d8f40c6368da3413…` | `24943ac1f6485123…` |
- ok: tip-143: one record per node
- ok: tip-143: every node on one height, tip and UTXO digest
- ok: tip-143: A recorded the targets the final chain has (blocks 143 and 144)
- ok: tip-143: B recorded the targets the final chain has (blocks 143 and 144)
- ok: tip-143: C recorded the targets the final chain has (blocks 143 and 144)
- ok: tip-143: D recorded the targets the final chain has (blocks 143 and 144)
- ok: tip-143: S recorded the targets the final chain has (blocks 143 and 144)
| tip-145 | A, B, C, D, S | 145 | `bc1712ab14c359dd…` | `475bbcbaec979745…` |
- ok: tip-145: one record per node
- ok: tip-145: every node on one height, tip and UTXO digest
- ok: tip-145: A recorded the targets the final chain has (blocks 145 and 146)
- ok: tip-145: B recorded the targets the final chain has (blocks 145 and 146)
- ok: tip-145: C recorded the targets the final chain has (blocks 145 and 146)
- ok: tip-145: D recorded the targets the final chain has (blocks 145 and 146)
- ok: tip-145: S recorded the targets the final chain has (blocks 145 and 146)
| seed-loss | A, B, C, D | 146 | `881bdc478586dc33…` | `d853f556e7bc7d79…` |
- ok: seed-loss: one record per node
- ok: seed-loss: every node on one height, tip and UTXO digest
- ok: seed-loss: A recorded the targets the final chain has (blocks 146 and 147)
- ok: seed-loss: B recorded the targets the final chain has (blocks 146 and 147)
- ok: seed-loss: C recorded the targets the final chain has (blocks 146 and 147)
- ok: seed-loss: D recorded the targets the final chain has (blocks 146 and 147)
| partition-ab | A, B | 147 | `676c01e01d16089a…` | `e436f0ac4d31f4d3…` |
- ok: partition-ab: one record per node
- ok: partition-ab: every node on one height, tip and UTXO digest
| rejoin | A, B, C, D | 149 | `3891ef05ab5e8a43…` | `12f08eb748c116a8…` |
- ok: rejoin: one record per node
- ok: rejoin: every node on one height, tip and UTXO digest
- ok: rejoin: A recorded the targets the final chain has (blocks 149 and 150)
- ok: rejoin: B recorded the targets the final chain has (blocks 149 and 150)
- ok: rejoin: C recorded the targets the final chain has (blocks 149 and 150)
- ok: rejoin: D recorded the targets the final chain has (blocks 149 and 150)
| final | A, B, C, D | 150 | `a357feea72b7ae78…` | `1037c89af764edd8…` |
- ok: final: one record per node
- ok: final: every node on one height, tip and UTXO digest
- ok: final: A recorded the targets the final chain has (blocks 150 and 151)
- ok: final: B recorded the targets the final chain has (blocks 150 and 151)
- ok: final: C recorded the targets the final chain has (blocks 150 and 151)
- ok: final: D recorded the targets the final chain has (blocks 150 and 151)
| partition-cd | C, D | 149 | `3891ef05ab5e8a43…` | `12f08eb748c116a8…` |
- ok: partition-cd: one record per node
- ok: partition-cd: every node on one height, tip and UTXO digest
- ok: partition-cd: C recorded the targets the final chain has (blocks 149 and 150)
- ok: partition-cd: D recorded the targets the final chain has (blocks 149 and 150)
- ok: partition-cd and rejoin recorded the same height, tip and UTXO digest
- ok: one UTXO digest for each (height, tip) across checkpoints and captures

## Hosted rehearsal gate (strict, `bqpcoin-testnet-1`)

- ok: every node on `bqpcoin-testnet-1`
- ok: the candidate's full commit given (--expect-commit)
- ok: final captures of exactly A, B, C, D
- ok: every checkpoint record has a height, a tip and a UTXO digest
- ok: maturity: recorded by exactly S, A, B, C (got A, B, C, S)
- ok: late-joiner: recorded by exactly S, A, B, C, D (got A, B, C, D, S)
- ok: payment-1: recorded by exactly S, A, B, C, D (got A, B, C, D, S)
- ok: tip-143: recorded by exactly S, A, B, C, D (got A, B, C, D, S)
- ok: tip-145: recorded by exactly S, A, B, C, D (got A, B, C, D, S)
- ok: seed-loss: recorded by exactly A, B, C, D (got A, B, C, D)
- ok: partition-ab: recorded by exactly A, B (got A, B)
- ok: partition-cd: recorded by exactly C, D (got C, D)
- ok: rejoin: recorded by exactly A, B, C, D (got A, B, C, D)
- ok: final: recorded by exactly A, B, C, D (got A, B, C, D)
- ok: maturity at height 100 or more
- ok: tip-143 at height 143
- ok: tip-145 at height 145
- ok: maturity ≤ late-joiner < payment-1 < tip-143 (payment 1 mined after the late joiner synced)
- ok: tip-145 < seed-loss < both partition sides (each side mined after the seed was lost)
- ok: partition-cd higher than partition-ab (the heavier side)
- ok: maturity: on the final chain
- ok: late-joiner: on the final chain
- ok: payment-1: on the final chain
- ok: tip-143: on the final chain
- ok: tip-145: on the final chain
- ok: seed-loss: on the final chain
- ok: partition-cd: on the final chain
- ok: rejoin: on the final chain
- ok: final: on the final chain
- ok: partition-ab: a branch the final chain doesn't have (the losing side)
- ok: rejoin equal to partition-cd (converged on the heavier side, nothing mined between)
- ok: final above rejoin (a block mined after rejoining)
- ok: the final checkpoint is the state every capture recorded

## Late joiner

- ok: D: sync time from its recorded tips: 58.1 s to height 100

## Propagation (first seen, from synchronised clocks)

152 tips seen by two or more nodes: median spread 0.765 s, largest 109416.492 s (between the first and last node to see each; a node that was down shows a large spread).

**All checks passed.**
