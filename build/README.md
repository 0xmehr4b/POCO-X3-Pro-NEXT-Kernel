# Build

`build.sh` rebuilds the kernel zips from pinned sources.

```sh
# Debian or Ubuntu x86_64, 16 cores and 32 GB RAM recommended
cp /path/to/your/boot.img test/boot-stock.img
CORE=1 TOOLCHAIN=neutron bash build.sh    # one quick test compile
TOOLCHAIN=neutron bash build.sh           # full build
```

Zips land in `~/vayu/`. The script uses its own step names. The release files are the
same zips with plain names:

| Step | Release build | Config |
|:--|:--|:--|
| `r13m` | Standard | `configs/config-standard` |
| `r13ms` | Hardened | `configs/config-hardened` |
| `r13mc21` | Clang 21 | same as standard, other compiler |
| `r12` | Fallback (not released) | standard without the last memory manager changes |

The script downloads 128 upstream patches by commit hash before it starts: 126 from Linux 4.19 CIP
(`patches/picks/r12/cip.txt`), one from YAAP and one from crDroid.

| File | |
|:--|:--|
| `build.sh` | Clones, patches, builds each step, checks it, packs it and test-installs the zip |
| `edits.py` | Small source edits. A failed edit stops the build |
| `mkdtboimg.py` | Packs `dtbo.img` |
| `test/ak3-test.sh` | Installs a zip onto fake partitions |
| `tune-module/` | Source of the tune module |
