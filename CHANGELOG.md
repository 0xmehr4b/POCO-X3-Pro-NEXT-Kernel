# Changelog

## December 22 update

**Fixed**
- **Crash screen.** After a kernel watchdog reset the phone stopped at the "T_T Crashed" screen until it
  was forced off. Download mode is now off by default, so the phone restarts by itself.
- **No crash log.** The persistent RAM log had no kernel-console zone. The last 2 MB of kernel log now
  survives a reset, in `/sys/fs/pstore/console-ramoops-0`.
- **Idle wake-ups.** KFENCE's sample timer woke an idle CPU twice a second. It is now deferrable and
  runs without static keys.
- **GPU fault handler.** With no process owning the faulting page table, the driver used a stale
  pointer. A process reference also leaked on every suppressed fault.
- **USB.** dwc3 deadlock when a device is unplugged while USB is suspended. Type-C power role race that
  could break enumeration on a PC.
- **Storage.** Six UFS suspend, resume and error-handler fixes.
- **GPU.** 13 KGSL reset, GMU fault and mmap fixes.
- Bus voting, PSI `cpu.pressure`, rmnet_ipa timeout, rdbg init and controller fixes (crDroid 17.0,
  15 to 20 December, 47 commits).

**Changed**
- Scheduler tick back to 100 Hz.
- No build path inside the kernel image.
- SuSFS sdcard monitor symbols renamed with the `susfs_` prefix, as upstream did.

**Not changed**
- The NoMount kernel driver stays on the previous version. NoMount 2.4.0 is days old and has open
  boot loop reports. The driver works with both the 2.3.1 and the 2.4.0 NoMount app.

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
