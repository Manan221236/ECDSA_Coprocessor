# Architecture

## Module hierarchy

| Module | Role |
|---|---|
| `interfacer` | AXI-Lite registers and 1024-bit DMA master (provided by the course) |
| `ecdsa` | Top level: decodes the operation, loads operands, writes results back, counts cycles |
| `ec_mult` | Scalar multiplication, left-to-right double-and-add. Reuses `ec_add` for every step |
| `ec_add` | Point addition in extended twisted Edwards coordinates |
| `montgomery` (3x) | 377-bit carry-save Montgomery multiplier, 4 bits per cycle |
| `adder` (one per multiplier) | 380-bit adder/subtractor, 2 pipeline stages of 190 bits |
| `modadder` | 377-bit modular adder/subtractor, fully pipelined, result after 5 cycles |

All coordinates stay in the Montgomery domain, so there is no conversion step.

## Montgomery multiplier

One radix-2 iteration computes `C = (C + a_i·B + q·M) / 2`. With `C` stored as two numbers, `C = S + K`, it becomes a single layer of full adders with no carry passed between bits:

```
q  = C[0] ^ (a_i & B[0])
X  = a_i ? (q ? B+M : B) : (q ? M : 0)
S' = (S ^ K ^ X) >> 1
K' = majority(S, K, X)
```

![Datapath of the multiplier: four chained carry-save layers form the loop, with one 2-stage adder outside it](images/montgomery-datapath.png)

Four of these layers are chained in each cycle. Iteration 0 is done while loading, and the other 376 take 94 cycles. The `adder` is used three times outside the loop: for `B+M` before it, then for `S+K` and the final `C-M`. The result is ready 103 cycles after the start pulse, or 106 cycles counted at the top level.

## Point addition schedule

| Step | Modular adder | `u_m0` | `u_m1` | `u_m2` |
|---|---|---|---|---|
| Batch 1 | `Yp-Xp`, `Yq-Xq`, `Yp+Xp`, `Yq+Xq`, `Z2 = Zp+Zp` | `A = (Yp-Xp)(Yq-Xq)` | `B = (Yp+Xp)(Yq+Xq)` | `C1 = Tp·Tq` |
| Batch 2 | `E = B-A`, `H = B+A` | `T' = E·H` | `D = Z2·Zq` | `C = C1·k` |
| Batch 3 | `F = D-C`, `G = D+C` | `X' = E·F` | `Y' = G·H` | `Z' = F·G` |

`u_m2` starts `C1` at once, while the modular adder prepares the operands for the other two. Computing `D` as `(Zp+Zp)·Zq` means no later addition has to wait for a doubling.

## Register map

Base address `0x40400000`, 32-bit registers.

| Register | Offset | Access | Meaning |
|---|---|---|---|
| `rin0` | 0x00 | write | bit 0: start, bits 11:8: operation. Write 0 after done |
| `rin1` | 0x04 | write | address of the input block, 128-byte aligned |
| `rin2` | 0x08 | write | address of the output block, 128-byte aligned |
| `rout0` | 0x00 | read | bit 0: done, 1: idle, 2: DMA error, 3: busy, 4: unknown operation |
| `rout1` | 0x04 | read | FPGA cycles of the last operation, without DMA |
| `rout2` | 0x08 | read | FSM state, for debugging |

Each operand is one 1024-bit word, zero-padded above its value. Word `i` is at the block address plus `i * 128`.

| Operation | Command | Input words | Output words |
|---|---|---|---|
| Montgomery multiplication | `0x001` | a, b, m | a·b·R⁻¹ mod m |
| Point addition | `0x101` | q, kR, P (x, y, z, t), E (x, y, z, t) | P + E (x, y, z, t) |
| Scalar multiplication | `0x201` | q, kR, P (x, y, z, t), scalar | scalar · P (x, y, z, t) |
| Modular addition | `0x301` | a, b, m | a + b mod m |
| Modular subtraction | `0x401` | a, b, m | a - b mod m |

`R = 2^377`, and `kR` is the curve constant `k` in Montgomery form.

To run an operation: write `rin1` and `rin2`, write the command, poll `rout0` for done, then write 0 to `rin0` and wait for idle. The DMA uses the coherent ACP port, so the C code needs no cache maintenance.
