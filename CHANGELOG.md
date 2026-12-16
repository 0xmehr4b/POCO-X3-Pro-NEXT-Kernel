# Changelog

## December 2026

**Fixed**
- Deep sleep. The audio codec's clock (`wcd-spi`) kept its request after a failed start
  at boot, so every suspend was cancelled. The request is now released.
- Mobile data offload. `rmnet_perf` and `rmnet_shs` were switched on but never compiled.
- Charger log flood. `cp_qc30` printed status lines as errors, 7 per second.
- Camera. The BPS block requested a random memory bandwidth at every start.
- zram. A swap read fetched eight pages. It now fetches one.
- Granting root no longer logs every running thread (KernelSU Next PR #1718).

**Added**
- `userfaultfd` for the Android 17 garbage collector.
- KFENCE, zeroed stack memory, LSE atomics, 300 Hz timer, Cortex-A76 tuning.
- Camera face detection and wired headset button changes from crDroid.
- The hardened build with Shadow Call Stack.
- A website with a feature list and build picker.

## Earlier work in this kernel

- MGLRU, 8 schedtune groups, schedutil and thermal node fixes.
- KernelSU Next UID and module fixes (PR #1786), NoMount fixes.
- SuSFS 2.4.0 with upstream fixes.
- Linux 4.14.357 backports for storage, memory, scheduler and procfs.
- Display and GPU commit path fixes, charger detection fixes, less log noise.
- Charging cap for unverified batteries raised from 2.0 A to 5.1 A.
