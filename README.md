<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/banner-dark.svg">
  <img src="assets/banner-light.svg" alt="NEXT kernel for POCO X3 Pro. Deep sleep 94 %, about 18 mA in an idle test." width="100%">
</picture>

<br>

# NEXT Kernel for POCO X3 Pro

[![Download](https://img.shields.io/badge/Download-6C5CE7?style=for-the-badge&logo=download&logoColor=white)](../../releases/latest)
[![Explore the features](https://img.shields.io/badge/Explore%20the%20features-0284C7?style=for-the-badge)](https://0xmehr4b.github.io/POCO-X3-Pro-NEXT-Kernel/)
[![Tested on Android 17](https://img.shields.io/badge/Tested%20on%20Android%2017-1A1B27?style=for-the-badge&logo=android&logoColor=white)](#compatibility)

[What's new](#whats-new) · [Results](#results) · [Download](#download) · [Install](#install) · [Charging](#charging) · [Features](#features) · [FAQ](#faq) · [Help](#something-off)

</div>

NEXT is a custom Linux 4.14 kernel for the Xiaomi POCO X3 Pro (`vayu` and
`bhima`, Qualcomm Snapdragon 860). It fixes a bug that kept the phone from ever
entering deep sleep, and it includes KernelSU Next root, SuSFS 2.4.0 hiding and
NoMount modules. Tested on Infinity-X 4.3 with Android 17.

AnymoreProject | Rebuilds by 0xmehr4b

## What's new

**December 24, 2026, second update**

- **Android can shrink apps instead of closing them.** Android 17 moves the memory of background apps into compressed swap, but older builds could not do it. On the test phone 410 attempts used to free 40 KB. Now 140 freed 2.3 GB.
- **USB fixes.** No hang when the USB mode changes, and tethering no longer reads past the end of a packet.
- **Memory accounting fixed.** Android 17's garbage collector made the kernel count app memory wrongly, so it freed memory from the wrong apps. After three hours of use the count was right to within 2 MB.
- **Audio lock fixed.** An interrupt at the wrong moment could hang a CPU.
- **More than 130 security and stability fixes.** From maintained Linux branches, up to November 2026.
- **CPU erratum 1286807.** The workaround the big cores in this chip need is now on.
- **Better crash log.** Correct times, and it names the task that hung.

Everything is in the [changelog](CHANGELOG.md). This release has only run for a
short time on the test phone.

## Results

| Measured on one phone | Before | NEXT |
|:--|--:|--:|
| Time in deep sleep, idle test, screen off | 0&nbsp;% | **94&nbsp;%** |
| Time in deep sleep, normal use, screen off | 0&nbsp;% | **86&nbsp;%** |
| Battery current, idle test, screen off | 130&nbsp;mA | **18&nbsp;mA** |

"Before" is this kernel before the deep sleep fix, on the same phone and ROM. The idle test ran 84 minutes before and 5.5 minutes after. Normal use is two checks of about an hour each. Drain in normal use is higher and depends on your apps. Scrolling shows no clear change: 0.4 to 2.4 % janky frames across runs.

**Why it never slept:** at boot, the audio chip's clock failed to start but kept
its request open, so every suspend was cancelled. NEXT drops the request.

## Download

| Tap to download | Choose it if |
|:--|:--|
| [**Standard**](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.24.2/NEXT-vayu-20261224.2-standard.zip) | Recommended. This is the build running on the test phone. |
| [**Hardened**](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.24.2/NEXT-vayu-20261224.2-hardened.zip) | Adds Shadow Call Stack. Not run on a phone in this release. |
| [**Clang 21**](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.24.2/NEXT-vayu-20261224.2-clang21.zip) | The standard kernel built with AOSP clang 21. Not run on a phone yet. |
| [Tune module](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.24.2/NEXT-tune-module.zip) | Optional. See [Tune module](#tune-module). |

Checksums are in [SHA256SUMS](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.24.2/SHA256SUMS). Older builds are in [Releases](../../releases).

## Install

> [!IMPORTANT]
> Back up `boot` and `dtbo` first. If your battery was replaced, read [Charging](#charging) before you flash.

1. Back up `boot` and `dtbo` in OrangeFox, TWRP or Kernel Flasher.
2. Flash the zip in recovery or with Kernel Flasher.
3. Reboot.
4. Install the [KernelSU Next manager **3.4.2**](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.4.2), normal or spoofed.

<details>
<summary><b>Go back to your old kernel</b></summary>
<br>

Flash your backup in recovery, or with fastboot:

```
fastboot flash boot boot-backup.img
fastboot flash dtbo dtbo-backup.img
```

</details>

## Charging

> [!WARNING]
> **Read this if your battery was replaced.** Batteries that fail Xiaomi's
> authentication check, which includes most replacements, get a higher charging
> cap: 5.1 A instead of 2.0 A. More current means more heat in a battery nobody
> has verified. If you don't trust your battery, don't use this kernel.

Temperature protection stays on. The 4.475 V fast charge mode stays off for
these batteries. The cap for verified batteries is not changed.

## Compatibility

For the POCO X3 Pro only, `vayu` and `bhima`.

| ROM | Status |
|:--|:--|
| Infinity-X 4.3, Android 17 | Tested |
| Other AOSP ROMs on the Android 13 Xiaomi vendor | Should work, not tested |
| MIUI, HyperOS | Not supported |

## Features

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/features-dark.svg">
  <img src="assets/features-light.svg" alt="Block diagram: root, hiding, memory, CPU, network, mobile data, display and protection connected to the Linux 4.14 core" width="100%">
</picture>

52 features in 7 groups. Tap a group to open it. A ✓ means it was seen working on
the test phone. The rest are in the build but were not tested one by one.

<details>
<summary><b>Root and hiding</b> (6)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **KernelSU Next** ✓ | Root with per-app control. Works with manager 3.4.2. |
| **SuSFS 2.4.0** ✓ | Hides paths, mounts, file details and memory maps from apps you choose. |
| **Version and command line spoofing** ✓ | SuSFS can show apps a stock kernel version and boot command line. |
| **SELinux hiding** ✓ | Cleans up SELinux answers given to apps, so root rules do not leak. |
| **NoMount** ✓ | Loads modules by redirecting file paths, so modules leave no extra mounts. |
| **No stall when you grant root** | Changing root access no longer writes one log line per running thread. |

</details>

<details>
<summary><b>Battery and charging</b> (5)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **Deep sleep works** ✓ | A stuck audio clock request blocked every suspend. It is now released when the clock fails to start. |
| **Quiet charger log** ✓ | The charger driver no longer floods the log, so the boot log survives a long charge. |
| **Charging cap for replaced batteries** | Raised from 2.0 A to 5.1 A for batteries that fail the authentication check. Read the battery warning before you flash. |
| **Charger detection fixes** | Better handling of chargers that do not support QC2, and charger detection that runs again when needed. |
| **Fewer idle wake-ups** ✓ | The memory checker no longer wakes an idle CPU twice a second, and the scheduler tick is back to 100 Hz. |

</details>

<details>
<summary><b>Speed and memory</b> (12)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **MGLRU** ✓ | A newer way for Linux to choose which memory to free. |
| **Correct memory accounting** ✓ | Android 17's garbage collector made the kernel count app memory wrongly, by 3 GB on the test phone, so it freed memory from the wrong apps. Fixed. |
| **App shrinking for Android 17** ✓ | Android can move the memory of background apps into compressed swap instead of closing them. It asks for this all the time, and older builds could not do it. |
| **Faster cleanup of closed apps** | Android's memory killer can free the memory of a closed app right away. |
| **Android 17 garbage collector** ✓ | `userfaultfd` is on, so Android runs its newer compacting collector. |
| **One page per swap read** ✓ | zram reads only the page an app asked for, not eight. |
| **zram compression** ✓ | LZ4, LZO, deflate and zstd. |
| **100 Hz tick** ✓ | The scheduler tick runs at the stock rate for this chip, with fewer wake-ups than 300 Hz. |
| **CPU scheduling** ✓ | schedutil with WALT load tracking, plus fixes for stuck and capped CPU speeds. |
| **8 schedtune groups** ✓ | Android 17 needs seven. With six, one group was never created. |
| **ThinLTO and Cortex-A76 tuning** | The whole kernel is optimised at link time and scheduled for the big cores. |
| **LSE atomics** | Uses the faster atomic instructions in this chip. |

</details>

<details>
<summary><b>Network</b> (5)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **Mobile data offload** ✓ | `rmnet_perf` and `rmnet_shs` are built in. They group mobile packets and spread the work across cores. |
| **TCP congestion control** ✓ | BBRplus by default. BBR, CUBIC, Westwood, H-TCP and Reno are there too. |
| **WireGuard** | VPN support inside the kernel, for apps that can use it. |
| **TTL and hop limit control** | iptables targets for IPv4 and IPv6. |
| **USB Ethernet** | Drivers for Realtek RTL8152 and ASIX AX88179 adapters, plus standard CDC devices. |

</details>

<details>
<summary><b>Display, camera and hardware</b> (12)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **30 to 120 Hz** ✓ | Modes at 30, 48, 50, 60, 90 and 120 Hz. |
| **KCAL colour control** | Adjust screen colour with any KCAL app. |
| **High brightness mode** | The control that Xiaomi Parts uses on supported ROMs. |
| **GPU driver fixes** | 13 GPU reset and fault fixes, plus a fault handler that could use a stale pointer and leak a reference. |
| **Storage fixes** | Six UFS fixes for suspend, resume and error recovery. |
| **Audio lock fix** | An interrupt at the wrong moment could hang a CPU while sound started or stopped. |
| **USB fixes** | No deadlock on unplug while USB sleeps, no race when the USB-C power role changes, no hang when the USB mode changes, and safe handling of tethering packets. |
| **Camera fixes** | Corrects a random memory bandwidth request at camera start, face detection readiness and memory unmapping. |
| **Wired headset buttons** | Button thresholds updated to the values crDroid uses on this phone. |
| **Touch range check** | Fixes a wrong bounds check in the touch driver. |
| **Infrared and NFC** | The stock IR and NFC drivers that current ROMs expect. |
| **USB gadget modes** | Keyboard and mouse (HID), MIDI and USB audio. |

</details>

<details>
<summary><b>Protection and recovery</b> (8)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **Security and stability fixes** | More than 130 fixes from maintained Linux branches, up to November 2026: network, USB, sound, ext4, F2FS and FUSE. |
| **Cortex-A76 erratum fix** | The workaround for ARM erratum 1286807, which the big cores in this chip need, is on. |
| **Shadow Call Stack** ✓ | Keeps return addresses in a separate place, so a memory bug cannot easily hijack the kernel. Hardened build only. |
| **KFENCE** ✓ | Watches for memory bugs while the phone runs, without waking idle CPUs. |
| **Zeroed stack memory** | New stack variables start at zero instead of leftover data. |
| **Hardened memory handling** | Address randomisation, protected kernel memory, stack protector, hardened user copy and free lists. |
| **Crash log** ✓ | The last 2 MB of kernel log survives a crash or reset, in `/sys/fs/pstore`. |
| **No crash screen** ✓ | After a kernel crash the phone restarts by itself instead of stopping at the crash screen. |

</details>

<details>
<summary><b>File systems</b> (4)</summary>
<br>

| Feature | What it does |
|:--|:--|
| **F2FS and EROFS** | Used by current Android ROMs. F2FS encryption included. |
| **exFAT** | Large USB drives and SD cards. |
| **Incremental FS and FUSE** | Needed by Android app installs and shared storage. |
| **OverlayFS** | For modules that still use it. |

</details>

**Not changed:** no overclock, no undervolt, and thermal limits stay as they are.

## Check it

Run as root. The line under each command is what you should see.

```sh
dmesg | grep -c wcd_spi_can_suspend
# 0

cat /sys/kernel/mm/lru_gen/enabled
# 0x0003

cat /proc/sys/vm/stat_refresh; dmesg | grep -c "vmstat_refresh.*-"
# 0

dumpsys activity cao | grep "Anon Memory Freed"
# numbers above 0 after some use

cat /proc/sys/vm/page-cluster
# 0

ls -d /sys/module/rmnet_perf
# /sys/module/rmnet_perf

cat /proc/sys/net/ipv4/tcp_congestion_control
# bbrplus

cat /sys/module/ramoops/parameters/console_size
# 2097152

cat /sys/module/msm_poweroff/parameters/download_mode
# 0
```

Settings may show a stock kernel version. That is SuSFS hiding the real one from apps.

## Tune module

Optional KernelSU module. It changes two values after boot.

| Setting | ROM default | Module |
|:--|--:|--:|
| `watermark_scale_factor` | 10 | 100 |
| top-app `prefer_idle` | 0 | 1 |

The first starts freeing memory earlier. The second lets UI threads prefer an
idle core. The effect is not measured yet. Remove it and reboot to undo.

## Something off?

| Problem | Try this |
|:--|:--|
| Manager says *Unsupported* | Install manager 3.4.2 |
| Boot loop | Flash your `boot` and `dtbo` backup |
| Phone restarted by itself | [Open an issue](../../issues/new/choose) with every file in `/sys/fs/pstore` |
| Anything else | [Open an issue](../../issues/new/choose) with `dmesg` and `logcat` |

## FAQ

<details>
<summary><b>Does NEXT fix battery drain on the POCO X3 Pro?</b></summary>
<br>

It fixes drain caused by the phone never entering deep sleep. On the test phone it went from no deep sleep at all to 86 % of the screen-off time in normal use. In a short idle test, current fell from about 130 mA to about 18 mA. Apps that keep the phone awake will still use battery.

</details>

<details>
<summary><b>Which KernelSU Next manager do I need?</b></summary>
<br>

Version 3.4.2, normal or spoofed. Newer dev builds need a GKI kernel and show Unsupported on this one.

</details>

<details>
<summary><b>Does it work with Infinity-X, crDroid or LineageOS?</b></summary>
<br>

It was tested on Infinity-X 4.3 with Android 17. Other AOSP ROMs on the Android 13 Xiaomi vendor should work, but they were not tested. MIUI and HyperOS are not supported.

</details>

<details>
<summary><b>Hardened or standard?</b></summary>
<br>

Choose standard. Hardened adds Shadow Call Stack, which makes some memory attacks harder, but it was not run on a phone in this release.

</details>

<details>
<summary><b>What if the phone crashes?</b></summary>
<br>

It restarts by itself. The last kernel log is then in /sys/fs/pstore. Attach every file in that folder to an issue.

</details>

<details>
<summary><b>Does it overclock?</b></summary>
<br>

No. CPU and GPU clocks and voltages stay stock.

</details>

<details>
<summary><b>Does it change charging?</b></summary>
<br>

Yes, for batteries that fail the authentication check, which includes most replacements. Their cap goes from 2.0 A to 5.1 A. The cap for verified batteries is not changed.

</details>

<details>
<summary><b>How do I go back?</b></summary>
<br>

Flash the boot and dtbo backup you made before installing, in recovery or with fastboot.

</details>

<details>
<summary><b>Is it bug free?</b></summary>
<br>

No kernel is. Every kernel zip passes a simulated install before release. Keep a backup.

</details>

## Source and credits

Build steps are in [build/README.md](build/README.md), changes in
[CHANGELOG.md](CHANGELOG.md), and everyone whose work is in here in
[CREDITS.md](CREDITS.md). Licensed under [GPL-2.0](LICENSE).
