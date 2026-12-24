# Changelog

## [December 24, 2026, second update](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/tag/2026.12.24.2)

**Added**
- **App shrinking for Android 17.** Android moves the memory of background apps into compressed swap with
  `process_madvise` (`MADV_PAGEOUT`, `MADV_COLD`). Linux 4.14 does not have it, and Android has no other way, so every
  attempt failed. It is now ported, and it works with MGLRU. On the test phone 410 attempts freed 40 KB before, and
  140 freed 2.3 GB after.
- **`process_mrelease`.** Android's memory killer uses it to free the memory of a closed app right away.

**Fixed**
- **USB mode change.** A USB service that waited for events held a lock, which could hang the switch to another mode.
- **USB tethering (NCM).** Packet lengths from the connected computer are now checked, so the kernel no longer reads
  past the end of a packet.

**Not changed**
- Everything else is the first December 24 build: same settings, same root and hiding versions, same charging cap,
  clocks, voltages and thermal limits.

## [December 24, 2026](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/tag/2026.12.24)

**Fixed**
- **Memory accounting.** Android 17's garbage collector uses `userfaultfd`. The kernel put each of its pages on
  the memory lists before it knew which app owned them, so the counters drifted (3 GB on the test phone). Reclaim
  then skipped some apps and took more from others. Pages now get their owner first. The bug came with
  `userfaultfd` in the December 17 build.
- **Audio.** A sound lock was taken without blocking interrupts, which could hang a CPU.
- **Crash log.** Times were wrong after the first sleep, and the watchdog's own messages were filtered out. The log
  now also names the task on every CPU that stopped answering.
- **CPU erratum.** The workaround for ARM erratum 1286807 was off. The big cores in this chip need it.
- **Security and stability.** 126 fixes from Linux 4.19 CIP (August to November 2026), a set of 4.19 backports from
  JDev09, and 11 more ported by hand: network, USB, sound, ext4, F2FS, FUSE, input, mobile data and LEDs.
- **MGLRU.** Follow-up fixes: page table walkers no longer wait for each other, and memory that cannot satisfy a
  request is skipped.
- A sign error in the memory counters, the UFS version read, and a controller driver that freed a USB request
  still in use.

**Removed**
- Two commits from an earlier update: a Wi-Fi suspend hook that never ran, and a mobile data change that shrank
  message fields the driver still reads at full size.

**Not changed**
- KernelSU Next stays on the core that matches manager 3.4.2. SuSFS 2.4.0 and the NoMount driver are the same.
- Charging cap, clocks, voltages and thermal limits.

**Correction**
- After a restart the kernel log is in `/sys/fs/pstore/dmesg-ramoops-0`. `console-ramoops-0` exists only after a
  panic. Attach every file in that folder to an issue.

## [December 22, 2026](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/tag/2026.12.22)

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

## [December 17, 2026](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/tag/2026.12)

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
