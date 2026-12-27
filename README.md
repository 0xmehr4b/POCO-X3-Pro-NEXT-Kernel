<a href="https://0xmehr4b.github.io/POCO-X3-Pro-NEXT-Kernel/"><img src="docs/banner.svg" alt="NEXT Kernel for POCO X3 Pro: KernelSU Next, SuSFS 2.4.0, Android 17, vayu and bhima" width="100%"></a>

# NEXT Kernel for POCO X3 Pro (vayu / bhima)

NEXT is a free custom kernel for the Xiaomi POCO X3 Pro (`vayu` and `bhima`, Snapdragon 860) on Android 17 custom ROMs. It has KernelSU Next root, SuSFS 2.4.0 root hiding and NoMount built in, and it lets the phone reach deep sleep.

**[Download the kernel](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.27/NEXT-vayu-20261227.zip)** · **[Download the manager](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.27/KernelSU-Next-manager-33769-spoofed.apk)** · [Website](https://0xmehr4b.github.io/POCO-X3-Pro-NEXT-Kernel/) · [Report a problem](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/issues)

| | |
|:--|:--|
| **Phone** | Xiaomi POCO X3 Pro, vayu and bhima, Snapdragon 860 (SM8150) |
| **Kernel** | Linux 4.14.357-openela |
| **Root** | KernelSU Next (UAPI 7), SuSFS 2.4.0, NoMount |
| **Tested on** | Infinity-X 4.3, Android 17 |
| **Should work, not tested** | Other AOSP ROMs on the Android 13 Xiaomi vendor |
| **Does not support** | MIUI, HyperOS |
| **Version** | December 27, 2026, GPL-2.0 |

## Install

1. **Back up.** Save boot and dtbo in OrangeFox, TWRP or Kernel Flasher.
2. **Flash.** Flash `NEXT-vayu-20261227.zip` in recovery or Kernel Flasher, then reboot.
3. **Install the manager.** Install the manager APK from this release and open it once. Older managers do not work with this kernel.
4. **Reboot again.** Root modules start after this second reboot.

## Read before you flash

> [!WARNING]
> **Replaced battery?** Batteries that fail Xiaomi's check, which includes most replacements, may charge at up to 5.1 A instead of 2.0 A. That means more heat. If you do not trust your battery, do not use this kernel. Temperature protection stays on.
>
> **RAM clock.** RAM runs at up to 2133 MHz. Earlier NEXT builds stopped at 2092 MHz. CPU and GPU clocks, voltages and thermal limits are not raised.

**Tested.** On one phone: Wi-Fi, camera, speaker, USB, storage, root modules, bypass charging and RAM (2,248 rounds of 128 MB without an error).

**Not tested yet.** Overnight battery use, calls, mobile data, Bluetooth audio, GPS and video recording.

## Features

- **Root and hiding.** KernelSU Next, SuSFS 2.4.0 and NoMount are in the kernel. Nothing else to patch.
- **Battery.** Deep sleep works, short alarms no longer block it, and the CPU is capped while the screen is off.
- **Bypass charging.** Run the phone from the charger and rest the battery. Write 0 to `/sys/class/power_supply/battery/charging_enabled` as root.
- **Smoothness.** GPU boost on touch, and kernel code ordered with AutoFDO profiles.
- **Memory.** MGLRU, zram that repacks idle pages, and the memory calls Android 17 uses to shrink cached apps.
- **Network.** BBRplus by default, with BBRv3, CAKE and WireGuard included.
- **Security.** Linux 4.19 CIP security fixes, KFENCE and zeroed stack memory.
- **Crash log.** After a crash, the log is kept in `/sys/fs/pstore`.

## FAQ

### Which ROMs work with NEXT Kernel?

It is tested on Infinity-X 4.3 with Android 17. Other AOSP ROMs that use the Android 13 Xiaomi vendor should work but are not tested. MIUI and HyperOS are not supported.

### How do I root a POCO X3 Pro with KernelSU Next?

Unlock the bootloader, install a supported custom ROM, flash NEXT Kernel, install the manager APK from the same release, open it once and reboot.

### Why does the manager say Unsupported?

The manager is too old. This kernel uses KernelSU UAPI 7 and needs the manager from this release.

### Why are my modules not running?

Open the new manager once, then reboot. Modules start on the next boot.

### How do I go back to my old kernel?

Flash your boot and dtbo backup in recovery, or use `fastboot flash boot boot.img` and `fastboot flash dtbo dtbo.img`.

### Does it work on POCO X3 NFC?

No. It is only for the POCO X3 Pro, vayu and bhima. The installer stops on other phones.

## Source code

Everything is in [`source/`](source): `next.patch` holds every change, and `build.sh` builds the kernel on Debian or Ubuntu.
The [full source tree](https://github.com/0xmehr4b/POCO-X3-Pro-NEXT-Kernel/releases/download/2026.12.27/NEXT-vayu-20261227-source.tar.xz) is in the release.

The manager is an unmodified [KernelSU Next build](https://github.com/KernelSU-Next/KernelSU-Next/actions/runs/51958879144).

Thanks to [AnymoreProject](https://github.com/AnymoreProject/android_kernel_vayu) (base kernel, SuSFS and MGLRU ports), [LineageOS](https://github.com/LineageOS/android_kernel_qcom_sm8150) (SM8150 base), [crDroid](https://github.com/crdroidandroid/android_kernel_xiaomi_sm8150) (device fixes), [Linux CIP](https://git.kernel.org/pub/scm/linux/kernel/git/cip/linux-cip.git) (4.19 security fixes), [KernelSU Next](https://github.com/KernelSU-Next/KernelSU-Next) (root), [simonpunk](https://gitlab.com/simonpunk/susfs4ksu) (SuSFS), [maxsteeel](https://github.com/maxsteeel/nomount) (NoMount), [Lvyana-ren](https://github.com/Lvyana-ren/Xen-Kernel) (KernelSU and SuSFS bridge), [JDev09](https://github.com/JDev09/android_kernel_vayu) (backports, AutoFDO), [YAAP](https://github.com/yaap/kernel_xiaomi_vayu) (refresh rate fix), [osm0sis](https://github.com/osm0sis/AnyKernel3) (AnyKernel3), [Neutron](https://github.com/Neutron-Toolchains) (clang), E404, Neptune, DerpFest, OOS-COS and hira (feature ideas and ports), xiaomi-sm8150-devs, and everyone in [commits.txt](source/commits.txt).

AnymoreProject | Rebuilds by 0xmehr4b · [GPL-2.0](LICENSE)
