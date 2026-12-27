### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
properties() { '
kernel.string=NEXT V16 | AnymoreProject | Rebuilds by 0xmehr4b
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=vayu
device.name2=bhima
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# boot shell variables (vayu/bhima: non-A/B, header v2 boot, separate dtbo)
BLOCK=boot;
IS_SLOT_DEVICE=0;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# V12+: staged output; progress goes to the recovery bar
ak_bar() { [ -n "$OUTFD" ] && echo "set_progress $1" >> /proc/self/fd/$OUTFD 2>/dev/null; sleep 0.25 2>/dev/null || sleep 1; }
ak_line() { ui_print "$1"; ak_bar "$2"; }
ak_line " " 0.10;
ak_line "  [=>        ]  NEXT V16 for vayu/bhima" 0.20;
ak_line "  [===>      ]  AnymoreProject | Rebuilds by 0xmehr4b" 0.30;
ak_line "  [=====>    ]  unpacking the current boot image" 0.40;

# boot install
# The ramdisk is not modified: dump_boot unpacks it, write_boot repacks it
# unchanged, writes Image + dtb.img into the boot image, then flashes dtbo.img.
dump_boot;

ak_line "  [=======>  ]  writing Image + dtb, flashing dtbo" 0.70;
write_boot;
ak_line "  [==========]  done" 1.00;
ui_print " ";
ui_print "  *  NEXT V16  -  AnymoreProject | Rebuilds by 0xmehr4b  *";
ui_print "  *  KernelSU-Next | SuSFS 2.4.0 | NoMount  *";
ui_print "  keep your boot + dtbo backup; reboot now";
ui_print " ";
## end boot install
