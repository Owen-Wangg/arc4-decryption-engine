# ARC4 Cracking Competition Submission

## Strategy

### Parallelism & Logic Optimizations:

My strategy focused on throwing more hardware at the problem and making each hardware unit faster.

1. **24 Cores**: I scaled up from 2 cores to 24 parallel cracking cores.

2. **Distributed Memory**: To support 24 cores, I gave each core its own copy of the memory so they never have to wait for each other.

3. **State Machine Optimization**:

    - KSA: I reduced the number of states needed to shuffle the array.

    - PRGA: I reduced the states needed to generate the keystream.

4. **Fail-Fast Logic**: If the decrypted text contains an invalid (non-ASCII) character, the core immediately stops checking that key and moves to the next one, saving thousands of cycles per bad key.

5. **Success Register**: Added a register to instantly latch and report the key as soon as it is valid.

## Performance

- **Board Name**: DE1-SoC

- **Original Crack Time** (Lab 3 Task 5): ~35 seconds

- **Improved Crack Time** (Bonus): ~2.0 seconds

## Speed-up Estimate

Estimated Speed-up: ~17.5x

### Justification:

- **Baseline**: My original doublecrack implementation took around 35 seconds to find the key for the demo.

- **Optimized**: My new 24-core design finds the same key in 2.0 seconds.

- **Calculation**: 35 seconds / 2.0 seconds = 17.5x speedup. This is achieved by combining the massive parallelism (24x hardware) with the efficiency gains from the optimized state machines and early-exit ASCII checks.
