#!/system/bin/sh
# vayu NEXT tune (V13). Runtime values only; removing the module
# and rebooting restores the vendor defaults.
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
sleep 20   # run after /vendor/bin/init.qcom.post_boot.sh has written its values
echo 100 > /proc/sys/vm/watermark_scale_factor
[ -w /dev/stune/top-app/schedtune.prefer_idle ] && echo 1 > /dev/stune/top-app/schedtune.prefer_idle
