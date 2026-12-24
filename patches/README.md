# Patches

Applied by `build/build.sh` on top of the pinned sources. Don't apply them by
hand. The script decides the order, what to skip, and checks the result.

| Folder | What |
|:--|:--|
| `kernel/` | Base series: charge cap, module boot fix, NoMount wiring, refresh rate list, display fix (`0008`, fetched by hash). `0002` and `0007` are skipped (already in SuSFS 2.4.0) |
| `wiring/` | KernelSU Next wiring and manual hooks, SuSFS upstream fixes, crDroid pstore fixes |
| `mglru/` | Follow-up fixes for the MGLRU port |
| `android17/` | Memory calls that Android 17 uses, and two USB gadget fixes |
| `KernelSU-Next/` | SuSFS bridge and SuSFS SIDs for KernelSU Next |
| `picks/rN/` | Upstream commits per build rung, listed in each `list.txt` |

A pick goes in only if it applies cleanly. Otherwise it is skipped and logged. A pick
that breaks the build or adds a compiler warning is reverted.

| Rung | Picks |
|:--|:--|
| `r1` | Device fixes |
| `r2` | Linux 4.14.357+1 to +17 backports, storage, mm, scheduler |
| `r3` | Display and GPU commit path |
| `r5` | procfs, smaps, IDA backports |
| `r7` | LineageOS schedtune 8 groups, crDroid 17.0 fixes |
| `r9` | crDroid 17.0: camera `cam_fd`, headset buttons, A76 tuning. The other three were already in the tree |
| `r10` | crDroid 17.0, 15 to 20 December: USB, UFS, GPU, bus, PSI, mobile data and controller fixes (47) |
| `r10d` | crDroid 17.0 display picks, from the December 22 display test. Not used now |
| `r12` | Linux 4.19 CIP security and stability fixes, August to November 2026 (126, fetched from `cip.txt`), and one JDev09 backport set |

Small one-line source edits live in `build/edits.py`, grouped by rung.
