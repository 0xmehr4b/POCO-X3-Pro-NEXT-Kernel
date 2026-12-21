#!/system/bin/sh
# vayu deep check: READ-ONLY. Changes no setting; does not read /proc/kmsg (that would steal logd's lines).
# Run as root from a script (inline `su -c` is partly denied on this setup):
#   adb push deepcheck.sh /data/local/tmp/ && adb shell su -c 'sh /data/local/tmp/deepcheck.sh'
#   adb pull /data/local/tmp/vayu-deepcheck <dest>
O=/data/local/tmp/vayu-deepcheck
rm -rf "$O"; mkdir -p "$O"
rn() { echo "### $*"; "$@" 2>&1; echo; }
c() { for f in "$@"; do [ -e "$f" ] && { echo "### $f"; cat "$f" 2>&1; echo; }; done; }

# 00 identity (root view; non-root uname/config.gz are spoofed by SuSFS/BRENE)
{ c /proc/version /proc/cmdline; rn uname -a; rn getprop ro.build.fingerprint; rn getprop ro.infinity.build.version
  rn getprop ro.build.version.security_patch; rn getprop ro.build.version.sdk; rn getprop ro.build.version.release_or_preview_display
  rn getprop ro.bpf.kver_override; rn getprop ro.boot.verifiedbootstate; rn getprop ro.product.board; rn getprop ro.boot.hwc
  c /sys/fs/selinux/enforce; rn uptime; } > "$O/00-identity.txt"

zcat /proc/config.gz > "$O/01-config-as-seen.txt" 2>&1
dmesg > "$O/02-dmesg.txt" 2>&1
logcat -d -b all -v threadtime > "$O/03-logcat-all.txt" 2>&1
logcat -d -b crash > "$O/03b-logcat-crash.txt" 2>&1
getprop > "$O/04-getprop.txt"

# 05 ART GC
{ rn getprop ro.dalvik.vm.enable_uffd_gc; rn getprop persist.device_config.runtime_native_boot.enable_uffd_gc_2
  rn getprop persist.device_config.runtime_native_boot.force_disable_uffd_gc; rn getprop dalvik.vm.heapsize; rn getprop dalvik.vm.heapgrowthlimit
  grep -iE 'userfaultfd|MMAP_TRYLOCK|CollectorType|uffd|mark.?compact' "$O/03-logcat-all.txt" | head -40; } > "$O/05-art-gc.txt"

# 06 memory
{ c /sys/kernel/mm/lru_gen/enabled /sys/kernel/mm/lru_gen/min_ttl_ms /proc/meminfo /proc/pressure/memory /proc/pressure/cpu /proc/pressure/io /proc/swaps
  for z in /sys/block/zram*; do c $z/comp_algorithm $z/disksize $z/mm_stat $z/io_stat $z/bd_stat $z/max_comp_streams; done
  for k in swappiness watermark_scale_factor min_free_kbytes extra_free_kbytes dirty_ratio dirty_background_ratio vfs_cache_pressure clean_low_kbytes clean_min_kbytes page-cluster stat_interval; do c /proc/sys/vm/$k; done
  rn getprop | grep -iE 'lmkd|low_ram|zram|swap|psi'; c /proc/vmstat; c /proc/buddyinfo /proc/pagetypeinfo; } > "$O/06-memory.txt"
dumpsys meminfo > "$O/06b-dumpsys-meminfo.txt" 2>&1

# 07 scheduler / cpu / gpu / io
{ for g in /dev/stune/*/; do echo "$g boost=$(cat ${g}schedtune.boost) prefer_idle=$(cat ${g}schedtune.prefer_idle) procs=$(wc -l < ${g}cgroup.procs)"; done
  for g in /dev/cpuset/*/; do echo "$g cpus=$(cat ${g}cpus 2>/dev/null)"; done
  for p in /sys/devices/system/cpu/cpufreq/policy*; do c $p/scaling_governor $p/scaling_min_freq $p/scaling_max_freq $p/cpuinfo_max_freq $p/scaling_available_frequencies $p/stats/time_in_state; ls $p/schedutil 2>/dev/null; for f in $p/schedutil/*; do c $f; done; done
  c /sys/devices/system/cpu/online /proc/sys/kernel/sched_boost /proc/sys/kernel/sched_upmigrate /proc/sys/kernel/sched_downmigrate
  for k in /sys/class/kgsl/kgsl-3d0/{devfreq/governor,devfreq/cur_freq,devfreq/available_frequencies,max_gpuclk,min_pwrlevel,idle_timer,gpu_busy_percentage,throttling,force_clk_on,bus_split}; do c $k; done
  for b in /sys/block/sd?; do c $b/queue/scheduler $b/queue/read_ahead_kb $b/queue/nr_requests $b/queue/iostats; done
  c /proc/diskstats /proc/interrupts /proc/softirqs /proc/stat; for s in /sys/devices/system/cpu/cpu0/cpuidle/state*; do echo "$s $(cat $s/name) usage=$(cat $s/usage) time=$(cat $s/time)"; done; } > "$O/07-sched-cpu-gpu-io.txt"

# 08 thermal + charging + battery (read only)
{ for t in /sys/class/thermal/thermal_zone*; do echo "$t $(cat $t/type 2>/dev/null) $(cat $t/temp 2>/dev/null)"; done
  for t in /sys/class/thermal/cooling_device*; do echo "$t $(cat $t/type 2>/dev/null) cur=$(cat $t/cur_state 2>/dev/null) max=$(cat $t/max_state 2>/dev/null)"; done
  for f in /sys/class/thermal/thermal_message/*; do c $f; done
  for s in battery usb bms main pc_port dc; do for f in /sys/class/power_supply/$s/*; do [ -f "$f" ] && echo "$f=$(cat $f 2>/dev/null | head -1)"; done; done
  rn dumpsys battery; rn dumpsys thermalservice; } > "$O/08-thermal-charge.txt" 2>&1

# 09 root stack
{ ls -laZ /data/adb /data/adb/ksu /data/adb/ksu/bin /data/adb/modules 2>&1; for m in /data/adb/modules/*/module.prop; do c $m; done
  for b in /data/adb/ksud /data/adb/ksu/bin/ksud; do [ -x $b ] && { rn $b -V; rn $b debug version; rn $b feature list 2>/dev/null; }; done
  for b in /data/adb/ksu/bin/ksu_susfs /data/adb/ksu/bin/susfs; do [ -x $b ] && { rn $b show version; rn $b show enabled_features; rn $b show variant; }; done
  ls -la /sys/kernel/nomount /proc/nomount 2>&1; grep -iE 'KernelSU|susfs|nomount|ksud|selinux_hide' "$O/02-dmesg.txt" | head -200
  ls -la /data/adb/brene 2>&1 | head; } > "$O/09-root-stack.txt" 2>&1

# 10 health summary
{ echo "### panics/warnings"; grep -nE 'WARNING:|BUG:|Oops|Unable to handle|Call trace|KFENCE|kernel BUG|soft lockup|hung_task|RCU stall|rcu_sched|Out of memory|oom-kill|lowmemorykiller|page allocation failure|tombstone' "$O/02-dmesg.txt" | head -100
  echo "### top repeated dmesg lines (normalised)"; sed -E 's/^\[[ 0-9.]+\] //; s/^<[0-9]+>\[[ 0-9.]+\] //; s/[0-9]+/N/g' "$O/02-dmesg.txt" | sort | uniq -c | sort -rn | head -60
  echo "### error-level kernel lines (top 60)"; grep -E '^<[0-3]>' "$O/02-dmesg.txt" | sed -E 's/^<[0-9]+>\[[ 0-9.]+\] //; s/[0-9]+/N/g' | sort | uniq -c | sort -rn | head -60
  echo "### avc denials (top 40)"; grep -o 'avc:  denied  { [^}]* } for .*scontext=[^ ]* tcontext=[^ ]* tclass=[^ ]*' "$O/03-logcat-all.txt" | sed -E 's/ (pid|ino|dev|path|name|comm)=[^ ]*//g' | sort | uniq -c | sort -rn | head -40
  echo "### NetBpfLoad"; grep -iE 'NetBpfLoad|bpfloader' "$O/02-dmesg.txt" "$O/03-logcat-all.txt" | grep -iE 'fail|error|abort|kver|done|success|exit' | head -40
  echo "### app crashes/ANR"; grep -cE 'FATAL EXCEPTION|ANR in' "$O/03-logcat-all.txt"; grep -E 'FATAL EXCEPTION|ANR in|Fatal signal' "$O/03-logcat-all.txt" | tail -30
  echo "### binder"; for f in /dev/binderfs/binder_logs/stats /dev/binderfs/binder_logs/failed_transaction_log; do [ -e $f ] && { echo "## $f"; head -60 $f; }; done; } > "$O/10-health.txt" 2>&1

# 11 perf / power snapshot
{ rn dumpsys meminfo -s; rn dumpsys gfxinfo; rn top -b -n 1 -m 30; rn dumpsys power; rn dumpsys display; rn dumpsys cpuinfo; rn dumpsys batterystats --charged; } > "$O/11-perf-power.txt" 2>&1
dumpsys SurfaceFlinger > "$O/11b-surfaceflinger.txt" 2>&1
rn cat /proc/net/snmp > "$O/12-net.txt" 2>&1; { rn ip addr; c /proc/sys/net/ipv4/tcp_congestion_control /proc/sys/net/ipv4/tcp_available_congestion_control /proc/sys/net/core/default_qdisc; } >> "$O/12-net.txt" 2>&1
# 13 deep sleep (debugfs is off in our builds; never read /sys/power/wakeup_count: it blocks)
{ c /sys/power/mem_sleep /sys/kernel/wdsp0/boot
  echo "### suspend aborts in dmesg"; grep -c 'wcd_spi_can_suspend' "$O/02-dmesg.txt"; grep -m3 -E 'RDSR status is zero|NOP1 failed|CLK_REQ failed|clk enable failed|Unbalanced clk_users' "$O/02-dmesg.txt"
  grep -E '^  (Time on battery|Time on battery screen off|Screen off discharge)' "$O/11-perf-power.txt"
  grep -A6 'All wakeup reasons' "$O/11-perf-power.txt"; grep -A8 'All kernel wake locks' "$O/11-perf-power.txt"; } > "$O/13-sleep.txt" 2>&1
# 14 root stack versions
{ rn /data/adb/ksud -V; rn /data/adb/ksud debug version; rn /data/adb/ksu/bin/susfs show version; rn /data/adb/ksu/bin/susfs show enabled_features; rn /data/adb/ksud feature list; } > "$O/14-rootstack-versions.txt" 2>&1
# 15 reboot / crash evidence (read only: pstore, boot reasons, tombstone/ANR lists, dropbox index)
{ rn getprop ro.boot.bootreason; rn getprop sys.boot.reason; rn getprop sys.boot.reason.last; rn getprop persist.sys.boot.reason.history
  c /proc/sys/kernel/panic /proc/sys/kernel/panic_on_oops; ls -la /sys/fs/pstore 2>&1
  for f in /sys/fs/pstore/*; do [ -f "$f" ] && { echo "### $f (last 16 KiB)"; tail -c 16384 "$f"; echo; }; done
  echo "### tombstones"; ls -la /data/tombstones 2>&1 | tail -20
  echo "### anr"; ls -la /data/anr 2>&1 | tail -20
  echo "### dropbox crash index"; dumpsys dropbox 2>&1 | grep -E 'SYSTEM_LAST_KMSG|SYSTEM_TOMBSTONE|SYSTEM_RESTART|SYSTEM_BOOT|kernel_panic|system_server_(crash|watchdog|anr)|system_app_(crash|anr)|data_app_(crash|anr|native_crash)' | tail -60
  echo "### lmkd kills in logcat"; grep -c 'lowmemorykiller: Kill' "$O/03-logcat-all.txt"; grep 'lowmemorykiller: Kill' "$O/03-logcat-all.txt" | tail -15
} > "$O/15-reboot-crash.txt" 2>&1
chmod -R a+r "$O"; echo "done: $O"; ls -la "$O"
