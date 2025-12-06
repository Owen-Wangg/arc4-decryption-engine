# ARC4 Decryption Engine

A brute-force ARC4 (RC4) key cracker in SystemVerilog for the Intel Cyclone V FPGA on the
DE1-SoC board. The design runs **24 independent cracking cores in parallel**. Each core has its
own copy of the ciphertext memory and rejects a candidate key early as soon as it produces a
non-printable character. On hardware it finds the demo key in **about 2.0 s**, compared with about
35 s for the original two-core design. That is a **~17.5x speedup**.

<p align="center">
  <img src="screenshots/FlowSummary.png" width="45%" alt="Quartus flow summary">
  <img src="screenshots/Fmax.png" width="45%" alt="Timing analysis Fmax">
</p>

## Contents

- [Background](#background)
- [Architecture](#architecture)
- [Optimizations](#optimizations)
- [Host Protocol](#host-protocol)
- [Repository Layout](#repository-layout)
- [Building and Running](#building-and-running)
- [Simulation](#simulation)
- [Results](#results)

## Background

ARC4 is a stream cipher. It turns a key into a pseudo-random keystream and XORs that keystream
with the message. This engine uses 24-bit keys (3 bytes), so the key space is 2<sup>24</sup>
(about 16.7 million) keys, which is small enough to search exhaustively in hardware.

The algorithm runs in three phases, each built as its own FSM:

| Phase | Module | Description |
| --- | --- | --- |
| Init | [`init.sv`](src/init.sv) | Fill the 256-byte state array: `S[i] = i` |
| Key scheduling (KSA) | [`ksa.sv`](src/ksa.sv) | For `i` in 0..255: `j = j + S[i] + key[i mod 3]`, swap `S[i]` and `S[j]` |
| Keystream (PRGA) | [`prga.sv`](src/prga.sv) | Generate keystream bytes and XOR each with a ciphertext byte to produce plaintext |

A candidate key is correct when every decrypted byte is printable ASCII (`0x20` to `0x7E`).

## Architecture

```
competition (top level, DE1-SoC I/O)
├── MBOX  : mbox_mem   host mailbox (start flag, done flag, recovered key)
├── CT    : ct_mem     length-prefixed ciphertext (written by the host)
├── PT    : pt_mem     length-prefixed plaintext (read by the host)
└── parallelcrack #(N_CORES = 24)
    └── gen_cores[0..23]
        ├── ct_mem     private copy of the ciphertext
        └── crack      walks keys i, i+24, i+48, ...
            ├── pt_mem private plaintext buffer
            └── arc4
                ├── s_mem  256-byte state array
                ├── init
                ├── ksa
                └── prga   (with early-exit success detection)
```

### `competition.sv`
The top-level FSM. It waits in `IDLE` until the host writes `0xFF` to `MBOX[0]`, then starts
`parallelcrack`. When a key is found, it writes the done flag and the three key bytes back to the
mailbox. Then it waits for the host to clear `MBOX[0]` so it can accept the next ciphertext. The
recovered key is also shown on `HEX5`-`HEX0`: blank while cracking, dashes if no key is found.

### `parallelcrack.sv`
A `generate` loop builds `N_CORES` copies of `crack`, each with a private ciphertext memory.
The control FSM:

1. **`INIT_READ` / `INIT_WRITE`**: copies the shared `CT` memory into all 24 private copies in one
   256-cycle broadcast.
2. **`CRACK`**: starts all cores. Core `i` tests keys `i, i + 24, i + 48, ...`, so the cores
   split the key space evenly and never overlap.
3. **`PT_READ` / `PT_WRITE`**: when any core reports a valid key, latches that core's index and
   copies its plaintext into the shared `PT` memory.

The core count is a single parameter, so it is easy to try different area/throughput trade-offs.

### `crack.sv`
Steps through its slice of the key space. For each candidate it runs one `arc4` pass and moves on
to the next key as soon as `arc4` reports failure.

## Optimizations

| Optimization | Effect |
| --- | --- |
| **24 parallel cores** (up from 2) | Search throughput scales roughly linearly with the core count |
| **Private ciphertext memory per core** | Cores never compete for a shared memory port |
| **Fewer FSM states in KSA and PRGA** | Fewer cycles per byte in the two phases that run 256 or more times per key |
| **Fail-fast in PRGA** | Stops a key on its first non-printable byte, which saves hundreds of cycles for almost every wrong key |
| **Latched success flag** | Records the winning key as soon as it is found |

See [`SUBMISSION.md`](SUBMISSION.md) for the full write-up and the speedup calculation.

## Host Protocol

The design talks to the host through three 256 × 8-bit single-port RAMs, accessed with Quartus's
**In-System Memory Content Editor**:

| Instance | Purpose |
| --- | --- |
| `MBOX` | `[0]` start flag (host writes `0xFF`), `[1]` done flag (FPGA writes `0xFF`), `[2..4]` key, big-endian |
| `CT` | Length-prefixed ciphertext, written by the host |
| `PT` | Length-prefixed plaintext, written by the FPGA |

1. The host loads the ciphertext into `CT` and sets `MBOX[0] = 0xFF`.
2. The FPGA cracks the ciphertext, writes the plaintext to `PT` and the key to `MBOX[2..4]`, then sets `MBOX[1] = 0xFF`.
3. The host clears `MBOX[0]`. The FPGA goes back to idle and is ready for the next ciphertext without a reset.

The full specification is in [`docs/competition-spec.md`](docs/competition-spec.md).

## Repository Layout

```
.
├── src/
│   ├── competition.sv          top level and host mailbox FSM
│   ├── parallelcrack.sv        N-core parallel cracker
│   ├── crack.sv                single-core key search
│   ├── arc4.sv                 init → KSA → PRGA sequencing
│   ├── init.sv, ksa.sv, prga.sv
│   ├── tb_rtl_*.sv             RTL testbenches for each module
│   ├── test*.memh / test*.mif  ciphertext test vectors
│   └── Quartus/                project, pin assignments, SDC, memory IP
├── screenshots/                Quartus utilization and timing reports
├── docs/competition-spec.md    original competition specification
└── SUBMISSION.md               optimization write-up
```

## Building and Running

**Requirements:** Intel Quartus Prime Lite (Cyclone V support) and a DE1-SoC board (`5CSEMA5F31C6`).

1. Open `src/Quartus/competition.qpf` in Quartus Prime.
2. Run **Processing → Start Compilation**. The pin assignments (`competition.qsf`) and the 50 MHz
   clock constraint (`competition.sdc`) are already in the project.
3. Program the board with the generated `competition.sof` using the **Programmer**.
4. Open **Tools → In-System Memory Content Editor**, load a ciphertext into `CT`, and write `FF`
   to `MBOX[0]`. The key appears on the seven-segment displays and in `MBOX[2..4]`.

## Simulation

Every module has an RTL testbench (`src/tb_rtl_<module>.sv`). The memories are Quartus
`altsyncram` IP, so simulation needs the `altera_mf_ver` library:

```tcl
# In ModelSim / Questa, from the src/ directory
vlib work
vlog Quartus/*.v *.sv
vsim -L altera_mf_ver work.tb_rtl_crack
run -all
```

The testbenches preload the memories from the `.memh` vectors. Use smaller keys for quick runs.

## Results

| Metric | Value |
| --- | --- |
| Board | DE1-SoC (Cyclone V `5CSEMA5F31C6`) |
| Cores | 24 |
| Baseline (2-core `doublecrack`) | ~35 s |
| This design | **~2.0 s** |
| Speedup | **~17.5x** |

Setup and hold reports are in [`screenshots/`](screenshots/screenshots.md).
