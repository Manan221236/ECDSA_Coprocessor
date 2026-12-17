# Design evolution

Almost all the work in an ECDSA verification is 377-bit Montgomery multiplication. This page follows that multiplier, and the point addition around it, from the first working version to the final one. Every version runs at 100 MHz, so fewer cycles translate directly into less time.

| Step | Change | Cycles per multiplication | Cycles per point addition | Verification | Setup slack | LUTs |
|---|---|---:|---:|---:|---:|---:|
| 1 | One shared multiplier with 4 lanes | 1,526 for 4 products | 4,645 | 52.8 ms | 0.218 ns | 13,259 |
| 2 | Three single-lane multipliers | 766 | 2,359 | 26.8 ms | 0.301 ns | 15,325 |
| 3 | Single-cycle adder (not kept) | 385 | 1,216 | 14.0 ms (a, b) | 0.041 ns | 15,562 |
| 4 | Carry-save loop, 2 bits per cycle | 197 | 652 | 7.5 ms (a) | 0.022 ns | 21,386 |
| 5 | 2-stage adder outside the loop | 200 | 661 | 7.6 ms (a) | 0.243 ns | 21,587 |
| 6 | Carry-save loop, 4 bits per cycle | 106 | 379 | 4.35 ms | 0.207 ns | 26,169 |
| 7 | Tighter point addition schedule | 106 | 343 | 3.94 ms | 0.128 ns | 26,343 |

(a) Measured on a different test signature from steps 1, 2, 6 and 7. On step 2 the two signatures were within about 1% of each other.
(b) Simulated. All other times were measured on the board.

## Step 1: four lanes sharing one adder

With a 4-stage pipelined adder, one Montgomery iteration has to wait four cycles for its own sum. To keep the adder busy, four independent multiplications were interleaved through the same pipeline.

This used the adder well but was slow to answer: every product took 1,526 cycles to arrive. A point addition cannot always supply four independent products, so lanes were often empty.

## Step 2: three separate multipliers

A 2-stage adder halves the wait per iteration, and three independent multipliers replace the shared one. Each product is available as soon as it is done. Verification became twice as fast for 16% more LUTs.

## Step 3: no pipeline in the loop

With a single-cycle 380-bit adder, one iteration takes one cycle. That halved the cycles again at almost no area cost, and showed how expensive pipeline stages inside the loop had been. The full carry chain now had to fit in one cycle, which left almost no timing margin, so we did not keep this version.

## Step 4: carry-save form

Keeping the running value as `S + K` removes the carry chain from the loop. One iteration is then a single layer of full adders, short enough to fit two per cycle. A normal adder is still needed three times per multiplication, outside the loop.

## Step 5: move the slow adder out of the way

The remaining timing problem was that outer adder. Pipelining it costs only 3 cycles per multiplication, because it is not in the loop. It made the design 1.4% slower but raised the slack from 0.022 to 0.243 ns, which made room for the next step.

## Step 6: four bits per cycle

Two more carry-save layers bring the loop from 188 to 94 cycles. The quotient bit of each layer depends only on the lowest bits of the previous one, so the added logic depth stays small. Verification became 1.74x faster than step 5 on the same signature.

We stopped at four. Going from two to four bits cost about 4,600 LUTs. Going to eight would cost roughly twice that for a smaller gain, and would put timing at risk.

## Step 7: tighten the point addition schedule

By now the multiplications were fast enough for the nine modular additions to matter. The modular adder was already pipelined but was being used one operation at a time. Two changes fixed that:

- Each group of additions is issued back to back, so a group of `n` takes `n + 6` cycles instead of `7n`.
- `D = 2·Zp·Zq` is computed as `(Zp+Zp)·Zq`. The doubling joins the first group, so nothing waits for it later.

Point addition went from 379 to 343 cycles for 174 extra LUTs. More than 90% of what remains is the three rounds of multiplication, so going further would need faster multipliers, not a better schedule.

## What we learned

1. **Pipeline stages inside a loop are expensive.** Each one is paid for 377 times per multiplication.
2. **Parallel units beat shared lanes when the work has dependencies.** They do not wait for a batch to fill.
3. **Remove the carry chain from the loop instead of shortening it.** Carry-save form made several iterations per cycle possible.
4. **Keep slow logic outside the loop.** There, an extra pipeline stage costs almost nothing.
