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
| `r10` | Standard | `configs/config-standard` |
| `r10s` | Hardened | `configs/config-hardened` |
| `r10c21` | Clang 21 | same as standard, other compiler |
| `r10d` | Display test (not released) | standard + 4 display picks |

| File | |
|:--|:--|
| `build.sh` | Clones, patches, builds each step, checks it, packs it and test-installs the zip |
| `edits.py` | Small source edits. A failed edit stops the build |
| `mkdtboimg.py` | Packs `dtbo.img` |
| `test/ak3-test.sh` | Installs a zip onto fake partitions |
| `tune-module/` | Source of the tune module |
