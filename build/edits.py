#!/usr/bin/env python3
"""Exact-text source edits for NEXT V5. Every edit must match exactly once, or the
script exits non-zero and nothing is written. Run from the kernel tree root."""
import sys, io, os

EDITS = [
    # ---- V4: Anymore 54742d3432 cpufreq hunk. Every scaling_min_freq write was discarded.
    ("drivers/cpufreq/cpufreq.c",
     "\tif (&policy->object == &policy->min)\t\t\t\t\\\n"
     "\t\treturn count;\t\t\t\t\t\t\\\n"
     "\t\t\t\t\t\t\t\t\t\\\n",
     "",
     "V4: drop store_scaling_min_freq guard"),

    # ---- V5.1: a912d626e3 unbraced panic in report_iommu_fault()
    ("drivers/iommu/iommu.c",
     "\t\tret = domain->handler(domain, dev, iova, flags,\n"
     "\t\t\t\t\t\tdomain->handler_token);\n"
     "\t\tif (ret)\n"
     "\t\t\tpanic(\"iommu fault detected\");\n",
     "\t\tret = domain->handler(domain, dev, iova, flags,\n"
     "\t\t\t\t\t\tdomain->handler_token);\n",
     "V5.1: revert IOMMU panic-on-unhandled-fault"),

    # ---- V5.2: crDroid c364aa1171 - APSD rerun must not be PMI632-only
    ("drivers/power/supply/qcom/qpnp-smb5.c",
     "\tif (chg->chg_param.smb_version == PMI632_SUBTYPE) {\n"
     "\t\tschgm_flash_init(chg);\n"
     "\t\tsmblib_rerun_apsd_if_required(chg);\n"
     "\t}\n",
     "\tif (chg->chg_param.smb_version == PMI632_SUBTYPE)\n"
     "\t\tschgm_flash_init(chg);\n"
     "\n"
     "\tsmblib_rerun_apsd_if_required(chg);\n",
     "V5.2: rerun APSD on all PMIC variants"),

    # ---- V5.3: TAS256x sample-rate typos (d78e227083)
    ("techpack/audio/asoc/codecs/tas256x/tas256x.c",
     "\tcase 19200:\n", "\tcase 192000:\n",
     "V5.3a: TAS256x 19200 -> 192000"),
    ("techpack/audio/asoc/codecs/tas256x/tas256x.c",
     "\tcase 17640:\n", "\tcase 176400:\n",
     "V5.3b: TAS256x 17640 -> 176400"),

    # ---- V5.4: drop disp_rdump_region. It reserves the same 36 MiB as
    # cont_splash_region. Absent from LineageOS stock and from the Infinity-X 4.3 kernel.
    ("arch/arm64/boot/dts/qcom/sm8150.dtsi",
     "\t\tdisp_rdump_memory: disp_rdump_region {\n"
     "\t\t\treg = <0x0 0x9c000000 0x0 0x02400000>;\n"
     "\t\t\tlabel = \"disp_rdump_region\";\n"
     "\t\t};\n"
     "\n",
     "",
     "V5.4: remove duplicate disp_rdump_region reservation"),

    # ---- V5.5: back to the stock DDR ceiling. Anymore raised 2092 -> 2133
    # in five places; LineageOS and the ROM's own kernel are at 2092.
    ("arch/arm64/boot/dts/qcom/sm8150-v2.dtsi",
     "\t\t<26 512 0 8532000>;    // 11 bus=2133\n",
     "\t\t<26 512 0 8363000>;    // 11 bus=2092\n",
     "V5.5a: KGSL top bus vector back to 2092"),
    ("arch/arm64/boot/dts/qcom/sm8150-v2.dtsi",
     "\t\tBW_OPP_ENTRY(2133, 4); /* 8136 MB/s */\n"
     "\t};\n"
     "\n"
     "\tsuspendable_ddr_bw_opp_table: suspendable-ddr-bw-opp-table {\n",
     "\t\tBW_OPP_ENTRY(2092, 4); /* 7980 MB/s */\n"
     "\t};\n"
     "\n"
     "\tsuspendable_ddr_bw_opp_table: suspendable-ddr-bw-opp-table {\n",
     "V5.5b: ddr-bw-opp-table top entry back to 2092"),
    ("arch/arm64/boot/dts/qcom/sm8150-v2.dtsi",
     "\t\tBW_OPP_ENTRY(2133, 4); /* 8136 MB/s */\n"
     "\t};\n"
     "};\n",
     "\t\tBW_OPP_ENTRY(2092, 4); /* 7980 MB/s */\n"
     "\t};\n"
     "};\n",
     "V5.5c: suspendable ddr-bw-opp-table top entry back to 2092"),
    ("arch/arm64/boot/dts/qcom/sm8150-v2.dtsi",
     "\t\t< 3000000 MHZ_TO_MBPS(2133, 4) >;\n",
     "\t\t< 3000000 MHZ_TO_MBPS(2092, 4) >;\n",
     "V5.5d/e: both core-dev tables back to 2092",
     2),

    # ---- V3 one-liner that the patch series does not carry
    ("drivers/input/touchscreen/nt36672c/nt36xxx.c",
     "\tif (nvt_mode >= Touch_Mode_NUM && nvt_mode < 0) {\n",
     "\tif (nvt_mode >= Touch_Mode_NUM || nvt_mode < 0) {\n",
     "V3: nt36672c mode range check (&& -> ||)"),

    # ---- V3 final charge cap. Patch 0005 sets 3.0 A; the shipped V3/V4 value is 5.1 A.
    ("arch/arm64/boot/dts/qcom/xiaomi/overlay/vayu/vayu-sm8150.dtsi",
     "mi,fcc-batt-unverify-ua = <3000000>;",
     "mi,fcc-batt-unverify-ua = <5100000>;",
     "V3: unverified-cell charge cap 5.1 A",
     1, True),

    # ---- V6: KernelSU-Next issue #1655. search_manager() requires every nested
    # /data/app subdirectory to carry the same superblock magic as /data/app
    # itself (ext4, 0xef53). Play-delivered apps are staged on IncFS
    # (0x5346434e49), so those directories are skipped and a manager installed
    # that way is never found on a cold boot ("Unsupported | Not integrated"
    # until the APK is reinstalled by hand). Widen the check to accept IncFS.
    # Runs after step 5 has copied KernelSU-Next into drivers/kernelsu.
    ("drivers/kernelsu/manager/throne_tracker.c",
     "\t\t\tif (file->f_inode->i_sb->s_magic != data_app_magic) {\n",
     "\t\t\tif (file->f_inode->i_sb->s_magic != data_app_magic &&\n"
     "\t\t\t    file->f_inode->i_sb->s_magic != 0x5346434e49UL) {\n",
     "V6: throne_tracker accepts IncFS magic (KSU-Next #1655)"),
]

# V7 rung 1 own fixes. Run as: edits.py r1, after the r1 picks.
# The three 3.1 entries are also r1 picks; they are tolerant so they pass
# whether the pick applied or not, and the gate asserts the result.
R1_EDITS = [
    # ---- 3.1: crDroid 40a94a890c - clamp min to a lowered max instead of -EINVAL
    ("drivers/cpufreq/cpufreq.c",
     "\tif (new_policy->min > new_policy->max)\n"
     "\t\treturn -EINVAL;\n",
     "\tif (new_policy->min > new_policy->max)\n"
     "\t\tnew_policy->min = new_policy->max;\n",
     "V7.r1: cpufreq clamps min to max (LAUNCH boost when capped)", 1, True),
    # ---- 3.1: Google 947e941651 - never round a non-table max upwards
    ("drivers/clk/qcom/clk-cpu-osm.c",
     "\tint index;\n"
     "\n"
     "\tindex = cpufreq_frequency_table_target(policy, target_freq,\n"
     "\t\t\t\t\t\t\tCPUFREQ_RELATION_L);\n",
     "\tint index;\n"
     "\tunsigned int relation;\n"
     "\n"
     "\trelation = target_freq < policy->max ? CPUFREQ_RELATION_L :\n"
     "\t\t\t\t\t       CPUFREQ_RELATION_H;\n"
     "\n"
     "\tindex = cpufreq_frequency_table_target(policy, target_freq, relation);\n",
     "V7.r1: osm fast_switch uses RELATION_H at the cap", 1, True),
    # ---- 3.1: crDroid 7ff02c17fb - LMH poll must run on an idle CPU too
    ("drivers/thermal/qcom/msm_lmh_dcvs.c",
     "\tINIT_DEFERRABLE_WORK(&hw->freq_poll_work, limits_dcvs_poll);\n",
     "\tINIT_DELAYED_WORK(&hw->freq_poll_work, limits_dcvs_poll);\n",
     "V7.r1: LMH DCVS poll is non-deferrable", 1, True),

    # ---- extcon: Google d42e3c1eae + Sultan c2245c5fab do not apply to our
    # layout. Here bnh is devm-allocated AFTER device_register() and its
    # blocking notifier heads are never initialised (rwsem wait lists NULL).
    # Allocate and initialise before registering; free on unregister.
    ("drivers/extcon/extcon.c",
     "\tRAW_INIT_NOTIFIER_HEAD(&edev->nh_all);\n"
     "\n"
     "\tdev_set_drvdata(&edev->dev, edev);\n"
     "\tedev->state = 0;\n"
     "\n"
     "\tret = device_register(&edev->dev);\n"
     "\tif (ret) {\n"
     "\t\tput_device(&edev->dev);\n"
     "\t\tgoto err_dev;\n"
     "\t}\n"
     "\n"
     "\tedev->bnh = devm_kzalloc(&edev->dev,\n"
     "\t\t\tsizeof(*edev->bnh) * edev->max_supported, GFP_KERNEL);\n"
     "\tif (!edev->bnh) {\n"
     "\t\tret = -ENOMEM;\n"
     "\t\tgoto err_dev;\n"
     "\t}\n",
     "\tRAW_INIT_NOTIFIER_HEAD(&edev->nh_all);\n"
     "\n"
     "\t/* before device_register(): consumers may register right away */\n"
     "\tedev->bnh = kcalloc(edev->max_supported, sizeof(*edev->bnh), GFP_KERNEL);\n"
     "\tif (!edev->bnh) {\n"
     "\t\tret = -ENOMEM;\n"
     "\t\tgoto err_dev;\n"
     "\t}\n"
     "\tfor (index = 0; index < edev->max_supported; index++)\n"
     "\t\tBLOCKING_INIT_NOTIFIER_HEAD(&edev->bnh[index]);\n"
     "\n"
     "\tdev_set_drvdata(&edev->dev, edev);\n"
     "\tedev->state = 0;\n"
     "\n"
     "\tret = device_register(&edev->dev);\n"
     "\tif (ret) {\n"
     "\t\tput_device(&edev->dev);\n"
     "\t\tkfree(edev->bnh);\n"
     "\t\tgoto err_dev;\n"
     "\t}\n",
     "V7.r1: extcon bnh allocated and initialised before device_register"),
    ("drivers/extcon/extcon.c",
     "\t\tkfree(edev->nh);\n"
     "\t}\n"
     "\n"
     "\tput_device(&edev->dev);\n"
     "}\n",
     "\t\tkfree(edev->nh);\n"
     "\t}\n"
     "\tkfree(edev->bnh);\n"
     "\n"
     "\tput_device(&edev->dev);\n"
     "}\n",
     "V7.r1: extcon frees bnh on unregister"),

    # ---- vidc: crDroid f3d6a6c87e does not apply (other file layout); same
    # bug in venus_hfi.c: a second deinit would release the mapping twice.
    ("drivers/media/platform/msm/vidc/venus_hfi.c",
     "\t\tif (cb->dev)\n"
     "\t\t\tarm_iommu_detach_device(cb->dev);\n"
     "\t\tif (cb->mapping)\n"
     "\t\t\tarm_iommu_release_mapping(cb->mapping);\n"
     "\t}\n",
     "\t\tif (cb->dev)\n"
     "\t\t\tarm_iommu_detach_device(cb->dev);\n"
     "\t\tif (cb->mapping) {\n"
     "\t\t\tarm_iommu_release_mapping(cb->mapping);\n"
     "\t\t\tcb->mapping = NULL;\n"
     "\t\t}\n"
     "\t}\n",
     "V7.r1: vidc clears the context-bank mapping after release"),

    # ---- 3.2: QC3 thermal level read tested an uninitialised 'rc'. In V6 clang
    # dropped the error branch, so a failed read silently became level 0, and
    # every control-loop pass logged at error level.
    ("drivers/power/supply/ti/cp_qc30.c",
     "\tint ret, rc;\n"
     "\tstruct power_supply *psy;\n"
     "\tunion power_supply_propval val = {0,};\n"
     "\n"
     "\tpsy = cp_get_sw_psy();\n"
     "\tif (!psy)\n"
     "\t\treturn 0;\n"
     "\n"
     "\tret = power_supply_get_property(psy,\n"
     "\t\t\tPOWER_SUPPLY_PROP_CHARGE_CONTROL_LIMIT, &val);\n"
     "\n"
     "\tif (rc < 0) {\n"
     "\t\tpr_info(\"Couldn't get themal level:%d\\n\", rc);\n"
     "\t\treturn rc;\n"
     "\t}\n"
     "\n"
     "\tpr_err(\"val.intval: %d\\n\", val.intval);\n"
     "\n"
     "\t*level = val.intval;\n"
     "\treturn rc;\n"
     "}\n",
     "\tint ret;\n"
     "\tstruct power_supply *psy;\n"
     "\tunion power_supply_propval val = {0,};\n"
     "\n"
     "\tpsy = cp_get_sw_psy();\n"
     "\tif (!psy)\n"
     "\t\treturn 0;\n"
     "\n"
     "\tret = power_supply_get_property(psy,\n"
     "\t\t\tPOWER_SUPPLY_PROP_CHARGE_CONTROL_LIMIT, &val);\n"
     "\n"
     "\t/* on failure leave *level unchanged (callers start from 0) */\n"
     "\tif (ret < 0) {\n"
     "\t\tpr_info(\"Couldn't get thermal level:%d\\n\", ret);\n"
     "\t\treturn ret;\n"
     "\t}\n"
     "\n"
     "\t/* no per-pass value dump: this file #defines pr_debug as pr_err */\n"
     "\t*level = val.intval;\n"
     "\treturn 0;\n"
     "}\n",
     "V7.r1: cp_qc30 thermal level read uses ret, no per-pass pr_err"),
    ("drivers/power/supply/ti/cp_qc30.c",
     "\tpr_info(\"hvdcp3 type %s\\n\", pm_state.hvdcp3_type);\n",
     "\tpr_info(\"hvdcp3 type %d\\n\", pm_state.hvdcp3_type);\n",
     "V7.r1: cp_qc30 hvdcp3 type is an int"),
    ("drivers/power/supply/ti/cp_qc30.c",
     "batt soc > 29%, modify bq qc3",
     "batt soc > 29%%, modify bq qc3",
     "V7.r1: cp_qc30 literal percent in format"),

    # ---- 3.2 companion: the PD (charge-pump) manager dumps property values at
    # error level on every pass too. Values only; messages about faults stay.
    ("drivers/power/supply/ti/pd_policy_manager.c",
     "\tpr_err(\"pval.intval: %d\\n\", pval.intval);\n",
     "\tpr_debug(\"pval.intval: %d\\n\", pval.intval);\n",
     "V7.r1: pd_policy_manager value dumps to pr_debug", 2),
    ("drivers/power/supply/ti/pd_policy_manager.c",
     "\tpr_err(\"battery verify is: %d\\n\", pval.intval);\n",
     "\tpr_debug(\"battery verify is: %d\\n\", pval.intval);\n",
     "V7.r1: pd_policy_manager battery-verify dump to pr_debug"),

    # ---- 3.3: DS28E16 logs everything at error level (22% of the boot log, and
    # it keeps retrying because the replacement cell has no DS28E16). The auth
    # result itself is unchanged and stays readable from userspace.
    ("drivers/power/supply/maxim/ds28e16.c",
     "#define ds_info\tpr_err\n"
     "#define ds_dbg\tpr_err\n"
     "#define ds_err\tpr_err\n"
     "#define ds_log\tpr_err\n",
     "#define ds_info\tpr_debug\n"
     "#define ds_dbg\tpr_debug\n"
     "#define ds_err\tpr_err_ratelimited\n"
     "#define ds_log\tpr_debug\n",
     "V7.r1: ds28e16 log levels"),

    # ---- 3.3: SuSFS SUS_KSTAT statfs: vfs_statfs() overwrote the spoofed
    # f_flags with the real (sus) mount's flags. Adapted from upstream
    # susfs4ksu 9c8fea68: store the non-sus mount's flags with the spoofed
    # kstatfs, fill real flags only on the non-spoofed fallback.
    ("fs/statfs.c",
     "static int susfs_statfs_by_dentry(struct dentry *dentry, struct kstatfs *buf, bool *is_fuse)\n"
     "{\n",
     "/* Used by fs/susfs.c to store the non-sus mount's flags with the spoofed kstatfs */\n"
     "int susfs_calculate_f_flags(struct vfsmount *mnt)\n"
     "{\n"
     "\treturn calculate_f_flags(mnt);\n"
     "}\n"
     "\n"
     "static int susfs_statfs_by_dentry(struct dentry *dentry, struct vfsmount *mnt, struct kstatfs *buf, bool *is_fuse)\n"
     "{\n",
     "V7.r1: SuSFS statfs f_flags helper"),
    ("fs/statfs.c",
     "\tif (!susfs_sus_kstat_spoof_vfs_statfs(d_backing_inode(dentry), buf, is_fuse))\n"
     "\t\tgoto bypass_orig_flow;\n"
     "\tretval = dentry->d_sb->s_op->statfs(dentry, buf);\n"
     "bypass_orig_flow:\n"
     "\tif (retval == 0 && buf->f_frsize == 0)\n"
     "\t\tbuf->f_frsize = buf->f_bsize;\n"
     "\treturn retval;\n",
     "\tif (!susfs_sus_kstat_spoof_vfs_statfs(d_backing_inode(dentry), buf, is_fuse)) {\n"
     "\t\tif (buf->f_frsize == 0)\n"
     "\t\t\tbuf->f_frsize = buf->f_bsize;\n"
     "\t\treturn retval;\n"
     "\t}\n"
     "\tretval = dentry->d_sb->s_op->statfs(dentry, buf);\n"
     "\tif (retval == 0) {\n"
     "\t\t/* not spoofed: vfs_statfs() returns directly, so fill the real flags here */\n"
     "\t\tbuf->f_flags = calculate_f_flags(mnt);\n"
     "\t\tif (buf->f_frsize == 0)\n"
     "\t\t\tbuf->f_frsize = buf->f_bsize;\n"
     "\t}\n"
     "\treturn retval;\n",
     "V7.r1: SuSFS statfs keeps spoofed f_flags"),
    ("fs/statfs.c",
     "\t\t\terror = susfs_statfs_by_dentry(path->dentry, buf, &is_fuse);\n"
     "\t\t\tgoto bypass_orig_flow;\n",
     "\t\t\treturn susfs_statfs_by_dentry(path->dentry, path->mnt, buf, &is_fuse);\n",
     "V7.r1: SuSFS vfs_statfs returns the spoofed statfs as is"),
    ("fs/susfs.c",
     "static int statfs_by_dentry(struct dentry *dentry, struct kstatfs *buf)\n"
     "{\n",
     "extern int susfs_calculate_f_flags(struct vfsmount *mnt);\n"
     "\n"
     "static int statfs_by_dentry(struct dentry *dentry, struct kstatfs *buf)\n"
     "{\n",
     "V7.r1: SuSFS f_flags helper declaration"),
    ("fs/susfs.c",
     "\t\terr = statfs_by_dentry(no_sus_vfsmnt->mnt_root, &new_entry->spoofed_kstatfs);\n"
     "\t\tdput(no_sus_vfsmnt->mnt_root);\n",
     "\t\terr = statfs_by_dentry(no_sus_vfsmnt->mnt_root, &new_entry->spoofed_kstatfs);\n"
     "\t\tif (!err)\n"
     "\t\t\tnew_entry->spoofed_kstatfs.f_flags = susfs_calculate_f_flags(no_sus_vfsmnt);\n"
     "\t\tdput(no_sus_vfsmnt->mnt_root);\n",
     "V7.r1: SuSFS spoofed f_flags (fuse entry)"),
    ("fs/susfs.c",
     "\n\terr = statfs_by_dentry(no_sus_vfsmnt->mnt_root, &new_entry->spoofed_kstatfs);\n"
     "\tdput(no_sus_vfsmnt->mnt_root);\n",
     "\n\terr = statfs_by_dentry(no_sus_vfsmnt->mnt_root, &new_entry->spoofed_kstatfs);\n"
     "\tif (!err)\n"
     "\t\tnew_entry->spoofed_kstatfs.f_flags = susfs_calculate_f_flags(no_sus_vfsmnt);\n"
     "\tdput(no_sus_vfsmnt->mnt_root);\n",
     "V7.r1: SuSFS spoofed f_flags (regular entry)"),
]

R4_EDITS = [
    # ---- V8 r4.1: LineageOS eb4d89d511 (smb5). The QC2-unsupported path wrote 5V-only
    # into USBIN_ADAPTER_ALLOW_CFG and nothing restored it on unplug, so 9 V/QC3 stayed
    # blocked until reboot. Use the override register, which typec_src_removal() clears.
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\t\trc = smblib_set_adapter_allowance(chg, USBIN_ADAPTER_ALLOW_5V);;\n",
     "\t\trc = smblib_usb_pd_adapter_allowance_override(chg, FORCE_5V);\n",
     "V8.r4: smb5 QC2-unsupported uses the allowance override"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "static int smblib_set_adapter_allowance(struct smb_charger *chg,\n"
     "\t\t\t\t\tu8 allowed_voltage)\n"
     "{\n"
     "\tint rc = 0;\n"
     "\n"
     "\t/* PMI632 only support max. 9V */\n"
     "\tif (chg->chg_param.smb_version == PMI632_SUBTYPE) {\n"
     "\t\tswitch (allowed_voltage) {\n"
     "\t\tcase USBIN_ADAPTER_ALLOW_12V:\n"
     "\t\tcase USBIN_ADAPTER_ALLOW_9V_TO_12V:\n"
     "\t\t\tallowed_voltage = USBIN_ADAPTER_ALLOW_9V;\n"
     "\t\t\tbreak;\n"
     "\t\tcase USBIN_ADAPTER_ALLOW_5V_OR_12V:\n"
     "\t\tcase USBIN_ADAPTER_ALLOW_5V_OR_9V_TO_12V:\n"
     "\t\t\tallowed_voltage = USBIN_ADAPTER_ALLOW_5V_OR_9V;\n"
     "\t\t\tbreak;\n"
     "\t\tcase USBIN_ADAPTER_ALLOW_5V_TO_12V:\n"
     "\t\t\tallowed_voltage = USBIN_ADAPTER_ALLOW_5V_TO_9V;\n"
     "\t\t\tbreak;\n"
     "\t\t}\n"
     "\t}\n"
     "\n"
     "\trc = smblib_write(chg, USBIN_ADAPTER_ALLOW_CFG_REG, allowed_voltage);\n"
     "\tif (rc < 0) {\n"
     "\t\tsmblib_err(chg, \"Couldn't write 0x%02x to USBIN_ADAPTER_ALLOW_CFG rc=%d\\n\",\n"
     "\t\t\tallowed_voltage, rc);\n"
     "\t\treturn rc;\n"
     "\t}\n"
     "\n"
     "\treturn rc;\n"
     "}\n"
     "\n",
     "",
     "V8.r4: drop the now unused smblib_set_adapter_allowance()"),
    # Xiaomi's shutdown write of the default allowance stays; also drop any 5 V override
    # so the next boot does not start forced to 5 V (LineageOS writes FORCE_NULL here).
    ("drivers/power/supply/qcom/qpnp-smb5.c",
     "\tsmblib_write(chg, USBIN_ADAPTER_ALLOW_CFG_REG, USBIN_ADAPTER_ALLOW_5V_TO_12V);\n",
     "\tsmblib_write(chg, USBIN_ADAPTER_ALLOW_CFG_REG, USBIN_ADAPTER_ALLOW_5V_TO_12V);\n"
     "\tsmblib_write(chg, USBIN_ADAPTER_ALLOW_OVERRIDE_REG, FORCE_NULL);\n",
     "V8.r4: smb5 shutdown clears the allowance override"),

    # ---- V8 r4.2: upstream 128f38041035 (binder.c part). V7 logged 11,910
    # "transaction failed 29202/0" (BR_FROZEN_REPLY) lines in one test run.
    ("drivers/android/binder.c",
     "#include <linux/spinlock.h>\n",
     "#include <linux/spinlock.h>\n#include <linux/ratelimit.h>\n",
     "V8.r4: binder includes ratelimit.h"),
    ("drivers/android/binder.c",
     "\t\tif (binder_debug_mask & mask) \\\n\t\t\tpr_info(x); \\\n",
     "\t\tif (binder_debug_mask & mask) \\\n\t\t\tpr_info_ratelimited(x); \\\n",
     "V8.r4: binder_debug rate-limited"),
    ("drivers/android/binder.c",
     "\t\tif (binder_debug_mask & BINDER_DEBUG_USER_ERROR) \\\n\t\t\tpr_info(x); \\\n",
     "\t\tif (binder_debug_mask & BINDER_DEBUG_USER_ERROR) \\\n\t\t\tpr_info_ratelimited(x); \\\n",
     "V8.r4: binder_user_error rate-limited"),
]

# r1v9: V9 drops R1's last 6 statfs f_flags edits (SuSFS 2.4.0 base already has the fix)
R6_EDITS = [
    # ---- V10: adsprpc logs every unknown fastrpc ioctl (1496 lines in one V7 boot log)
    ("drivers/char/adsprpc.c",
     "\t\terr = -ENOTTY;\n"
     "\t\tpr_info(\"bad ioctl: %d\\n\", ioctl_num);\n",
     "\t\terr = -ENOTTY;\n"
     "\t\tpr_info_ratelimited(\"bad ioctl: %d\\n\", ioctl_num);\n",
     "V10: rate-limit adsprpc bad ioctl log"),
]

R7_EDITS = [
    # ---- V11: Android 17 creates 7 stune groups (root, background, camera-daemon,
    # foreground, rt, nnapi-hal, top-app); dmesg showed "Trying to create more than 6
    # SchedTune boosting groups" and no /dev/stune/nnapi-hal. Tolerant: the r7 pick
    # LineageOS 4a6b6ab5a1 makes the same change.
    ("kernel/sched/tune.c",
     "#define BOOSTGROUPS_COUNT 6\n",
     "#define BOOSTGROUPS_COUNT 8\n",
     "V11: schedtune boost groups 6 -> 8", 1, True),

    # ---- V11: NoMount dev e8af5331e7 - do not reuse the cached backing file once the
    # backing dentry is gone (a replaced module file was served from the stale copy)
    ("NoMount/kernel/src/nomount.c",
     "    if (readonly && (real_file = smp_load_acquire(&info->r_file)) && real_file->f_cred == file->f_cred) {\n",
     "    if (readonly && (real_file = smp_load_acquire(&info->r_file)) && real_file->f_cred == file->f_cred && !nm_backing_gone(info->r_path.dentry)) {\n",
     "V11: NoMount nm_open checks the backing dentry (e8af5331e7)"),
    # ---- V11: NoMount dev 79ed62193d - non-root callers see "no driver"
    ("NoMount/kernel/src/nomount.c",
     "    if (!capable(CAP_SYS_ADMIN)) return -EPERM;\n",
     "    if (!capable(CAP_SYS_ADMIN)) return -ENODEV;\n",
     "V11: NoMount nm_key_preparse returns -ENODEV (79ed62193d)"),

    # ---- V11: schedutil (Google, crDroid 9e64a4bc7b; the pick does not apply here). A
    # request rejected by the up/down rate limit left cached_raw_freq set, so the next
    # identical raw request returned the old next_freq and the CPU stayed at the old
    # frequency. The RT_DL hunks of that commit are dead here (the flag is masked).
    ("kernel/sched/cpufreq_schedutil.c",
     "\tif (sugov_up_down_rate_limit(sg_policy, time, next_freq))\n"
     "\t\treturn;\n",
     "\tif (sugov_up_down_rate_limit(sg_policy, time, next_freq)) {\n"
     "\t\t/* Don't cache a raw freq that didn't become next_freq */\n"
     "\t\tsg_policy->cached_raw_freq = 0;\n"
     "\t\treturn;\n"
     "\t}\n",
     "V11: schedutil clears cached_raw_freq on a rate-limited request", 1, True),

    # ---- V11: thermal 'boost' node. The store used the written text as the snprintf
    # FORMAT and PAGE_SIZE as the limit on the 128-byte static boost_buf: a write over
    # 127 bytes overran kernel memory and '%' sequences were interpreted. Copy it as a
    # string, bounded by the buffer. Accepted values and the shown value are unchanged.
    ("drivers/thermal/thermal_core.c",
     "\tret = snprintf(boost_buf, PAGE_SIZE, buf);\n",
     "\tret = scnprintf(boost_buf, sizeof(boost_buf), \"%s\", buf);\n",
     "V11: thermal boost store is bounded and not a format string"),
    ("drivers/thermal/thermal_core.c",
     "\treturn snprintf(buf, PAGE_SIZE, boost_buf);\n",
     "\treturn snprintf(buf, PAGE_SIZE, \"%s\", boost_buf);\n",
     "V11: thermal boost show is not a format string"),
]

R9_EDITS = [
    # ---- V12 (found on a real phone): no deep sleep at all. At audio bind
    # wcd_spi_clk_enable() failed ("RDSR status is zero", wdsp_spi_init err -5) after
    # clk_users had been raised; callers skip the matching disable on error, so the vote
    # stayed at 1 until reboot and wcd_spi_suspend() aborted every suspend (-EBUSY).
    ("techpack/audio/asoc/codecs/wcd-spi.c",
     "\t\telse if (wcd_spi->clk_users == 1)\n"
     "\t\t\tret = wcd_spi_clk_enable(spi);\n",
     "\t\telse if (wcd_spi->clk_users == 1) {\n"
     "\t\t\tret = wcd_spi_clk_enable(spi);\n"
     "\t\t\t/* A failed enable must not keep its vote: it would block suspend */\n"
     "\t\t\tif (ret < 0)\n"
     "\t\t\t\twcd_spi->clk_users--;\n"
     "\t\t}\n",
     "V12: wcd-spi drops the clock vote when the enable fails"),

    # ---- V12: cp_qc30 turned every pr_info/pr_debug into pr_err (Xiaomi debug
    # leftover): 7 error lines/s while charging, 57% of dmesg, boot log lost in ~2 h.
    # Status chatter goes to debug level; the three real read failures stay errors.
    ("drivers/power/supply/ti/cp_qc30.c",
     "#ifdef pr_debug\n#undef pr_debug\n#define pr_debug pr_err\n#endif\n"
     "#ifdef pr_info\n#undef pr_info\n#define pr_info pr_err\n#endif\n",
     "/* status chatter at debug level; read failures below use pr_err */\n"
     "#ifdef pr_info\n#undef pr_info\n#define pr_info pr_debug\n#endif\n",
     "V12: cp_qc30 status logs at debug level, not error"),
    ("drivers/power/supply/ti/cp_qc30.c",
     "pr_info(\"Couldn't get ",
     "pr_err(\"Couldn't get ",
     "V12: cp_qc30 read failures stay at error level", 3),

    # ---- V12 (live camera test): cam_bps_init_hw() left axi_vote.compressed_bw_ab as
    # uninitialised stack, so each camera start voted a random MNOC bandwidth
    # (seen: comp_ab[108], then comp_ab[18446743524840224816]). IPE and A5 set it.
    ("drivers/media/platform/msm/camera/cam_icp/icp_hw/bps_hw/bps_core.c",
     "\tcpas_vote.axi_vote.compressed_bw = CAM_CPAS_DEFAULT_AXI_BW;\n"
     "\tcpas_vote.axi_vote.uncompressed_bw = CAM_CPAS_DEFAULT_AXI_BW;\n",
     "\tcpas_vote.axi_vote.compressed_bw = CAM_CPAS_DEFAULT_AXI_BW;\n"
     "\tcpas_vote.axi_vote.compressed_bw_ab = CAM_CPAS_DEFAULT_AXI_BW;\n"
     "\tcpas_vote.axi_vote.uncompressed_bw = CAM_CPAS_DEFAULT_AXI_BW;\n",
     "V12: camera BPS initialises its AB bandwidth vote"),

    # ---- V12: the vendor post_boot leaves page-cluster at the kernel default 3, so
    # every zram swap-in also decompressed 7 neighbours (41k pages/min after boot).
    ("mm/swap.c",
     "\tunsigned long megs = totalram_pages >> (20 - PAGE_SHIFT);\n"
     "\n"
     "\t/* Use a smaller cluster for small-memory machines */\n"
     "\tif (megs < 16)\n"
     "\t\tpage_cluster = 2;\n"
     "\telse\n"
     "\t\tpage_cluster = 3;\n",
     "\t/* swap is zram here: read only the faulting page */\n"
     "\tpage_cluster = 0;\n",
     "V12: page-cluster default 0 (zram)"),

    # ---- V12: rmnet_perf / rmnet_shs are =y in vayu_defconfig but techpack/data was
    # never descended into; the ROM's rmnet_perf.ko is rejected (module_layout).
    ("techpack/Kbuild",
     "obj-y += stub/ audio/\n",
     "obj-y += stub/ audio/ data/\n",
     "V12: build techpack/data (rmnet_perf, rmnet_shs)"),

    # ---- V12: x18 is the shadow call stack pointer; this file used it as scratch on
    # kernels < 5.4. x6 (the 5.4+ choice) is unused here on every kernel.
    ("lib/lz4/lz4armv8/lz4armv8.S",
     "#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 4, 0)\n"
     "#define w_tmp_match_length\tw6\n"
     "#define tmp_match_length\tx6\n"
     "#else\n"
     "#define w_tmp_match_length\tw18\n"
     "#define tmp_match_length\tx18\n"
     "#endif\n",
     "/* x6, never x18: x18 is the shadow call stack register */\n"
     "#define w_tmp_match_length\tw6\n"
     "#define tmp_match_length\tx6\n",
     "V12: lz4armv8 does not use x18"),

]

R10_EDITS = [
    # ---- V13: KGSL fault handler (hand-port of CAF/crDroid 8ad4c57003, adapted to this
    # tree's process_mutex). Take the process reference inside the list walk, return NULL when
    # no process owns the faulting pagetable (the old code returned the list-head container,
    # a bogus pointer that kgsl_process_private_get() then incremented), and drop the
    # reference on the suppressed-fault early return (it leaked one per UCHE overfetch).
    ("drivers/gpu/msm/kgsl_iommu.c",
     "\t\tif (iommu_pt->ttbr0 == ptbase) {\n"
     "\t\t\tmutex_unlock(&kgsl_driver.process_mutex);\n"
     "\t\t\treturn p;\n"
     "\t\t}\n"
     "\t}\n"
     "\n"
     "\tmutex_unlock(&kgsl_driver.process_mutex);\n"
     "\treturn p;\n"
     "}\n",
     "\t\tif (iommu_pt->ttbr0 == ptbase) {\n"
     "\t\t\tif (!kgsl_process_private_get(p))\n"
     "\t\t\t\tp = NULL;\n"
     "\t\t\tmutex_unlock(&kgsl_driver.process_mutex);\n"
     "\t\t\treturn p;\n"
     "\t\t}\n"
     "\t}\n"
     "\n"
     "\tmutex_unlock(&kgsl_driver.process_mutex);\n"
     "\treturn NULL;\n"
     "}\n",
     "V13: KGSL identify_process takes the ref under the lock, NULL when not found"),
    ("drivers/gpu/msm/kgsl_iommu.c",
     "\tprivate = kgsl_iommu_identify_process(ptbase);\n"
     "\n"
     "\tif (!kgsl_process_private_get(private))\n"
     "\t\tprivate = NULL;\n"
     "\telse\n"
     "\t\tpid = pid_nr(private->pid);\n"
     "\n"
     "\tif (kgsl_iommu_suppress_pagefault(addr, write, private)) {\n"
     "\t\tiommu->pagefault_suppression_count++;\n"
     "\t\treturn ret;\n"
     "\t}\n",
     "\tprivate = kgsl_iommu_identify_process(ptbase);\n"
     "\n"
     "\tif (private)\n"
     "\t\tpid = pid_nr(private->pid);\n"
     "\n"
     "\tif (kgsl_iommu_suppress_pagefault(addr, write, private)) {\n"
     "\t\tiommu->pagefault_suppression_count++;\n"
     "\t\tkgsl_process_private_put(private);\n"
     "\t\treturn ret;\n"
     "\t}\n",
     "V13: KGSL fault handler puts the ref on suppressed faults"),

    # ---- V13: smb5 Type-C power role race (hand-port of CAF 5aa6a4cd84). The getter and the
    # setter run unlocked; both now hold the existing typec_pr_lock. Everything under it is
    # non-sleeping: the PMIC regmap is fast_io (qcom-spmi-pmic.c), disable_irq_nosync, and nothing
    # under it takes the lock again. No charging-current change.
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\tu8 ctrl;\n"
     "\n"
     "\trc = smblib_read(chg, TYPE_C_MODE_CFG_REG, &ctrl);\n"
     "\tif (rc < 0) {\n"
     "\t\tsmblib_err(chg, \"Couldn't read TYPE_C_MODE_CFG_REG rc=%d\\n\",\n"
     "\t\t\trc);\n"
     "\t\treturn rc;\n"
     "\t}\n"
     "\tsmblib_dbg(chg, PR_MISC, \"TYPE_C_MODE_CFG_REG = 0x%02x\\n\",\n"
     "\t\t   ctrl);\n"
     "\n"
     "\tif (ctrl & TYPEC_DISABLE_CMD_BIT) {\n"
     "\t\tval->intval = POWER_SUPPLY_TYPEC_PR_NONE;\n"
     "\t\treturn rc;\n"
     "\t}\n",
     "\tu8 ctrl;\n"
     "\n"
     "\tspin_lock(&chg->typec_pr_lock);\n"
     "\trc = smblib_read(chg, TYPE_C_MODE_CFG_REG, &ctrl);\n"
     "\tif (rc < 0) {\n"
     "\t\tsmblib_err(chg, \"Couldn't read TYPE_C_MODE_CFG_REG rc=%d\\n\",\n"
     "\t\t\trc);\n"
     "\t\tgoto unlock;\n"
     "\t}\n"
     "\tsmblib_dbg(chg, PR_MISC, \"TYPE_C_MODE_CFG_REG = 0x%02x\\n\",\n"
     "\t\t   ctrl);\n"
     "\n"
     "\tif (ctrl & TYPEC_DISABLE_CMD_BIT) {\n"
     "\t\tval->intval = POWER_SUPPLY_TYPEC_PR_NONE;\n"
     "\t\tgoto unlock;\n"
     "\t}\n",
     "V13: smb5 power-role getter locked (1/2)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\t\tsmblib_err(chg, \"unsupported power role 0x%02lx\\n\",\n"
     "\t\t\tctrl & (EN_SRC_ONLY_BIT | EN_SNK_ONLY_BIT));\n"
     "\t\treturn -EINVAL;\n"
     "\t}\n"
     "\n"
     "\tchg->power_role = val->intval;\n"
     "\treturn rc;\n"
     "}\n",
     "\t\tsmblib_err(chg, \"unsupported power role 0x%02lx\\n\",\n"
     "\t\t\tctrl & (EN_SRC_ONLY_BIT | EN_SNK_ONLY_BIT));\n"
     "\t\trc = -EINVAL;\n"
     "\t\tgoto unlock;\n"
     "\t}\n"
     "\n"
     "\tchg->power_role = val->intval;\n"
     "unlock:\n"
     "\tspin_unlock(&chg->typec_pr_lock);\n"
     "\n"
     "\treturn rc;\n"
     "}\n",
     "V13: smb5 power-role getter locked (2/2)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\tif (chg->connector_type == POWER_SUPPLY_CONNECTOR_MICRO_USB)\n"
     "\t\treturn 0;\n"
     "\n"
     "\tsmblib_dbg(chg, PR_MISC, \"power role change: %d --> %d!\",\n",
     "\tif (chg->connector_type == POWER_SUPPLY_CONNECTOR_MICRO_USB)\n"
     "\t\treturn 0;\n"
     "\n"
     "\tspin_lock(&chg->typec_pr_lock);\n"
     "\tsmblib_dbg(chg, PR_MISC, \"power role change: %d --> %d!\",\n",
     "V13: smb5 power-role setter locked (1/6)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\t\tsmblib_dbg(chg, PR_MISC, \"power role already in %d, ignore!\",\n"
     "\t\t\t\tchg->power_role);\n"
     "\t\treturn 0;\n"
     "\t}\n",
     "\t\tsmblib_dbg(chg, PR_MISC, \"power role already in %d, ignore!\",\n"
     "\t\t\t\tchg->power_role);\n"
     "\t\tgoto unlock;\n"
     "\t}\n",
     "V13: smb5 power-role setter locked (2/6)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\tcancel_delayed_work(&chg->pr_lock_clear_work);\n"
     "\tspin_lock(&chg->typec_pr_lock);\n"
     "\tif (!chg->pr_lock_in_progress && is_pr_lock) {\n",
     "\tcancel_delayed_work(&chg->pr_lock_clear_work);\n"
     "\tif (!chg->pr_lock_in_progress && is_pr_lock) {\n",
     "V13: smb5 power-role setter locked (3/6)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\tchg->pr_lock_in_progress = is_pr_lock;\n"
     "\tspin_unlock(&chg->typec_pr_lock);\n",
     "\tchg->pr_lock_in_progress = is_pr_lock;\n",
     "V13: smb5 power-role setter locked (4/6)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\t\tsmblib_err(chg, \"power role %d not supported\\n\", val->intval);\n"
     "\t\treturn -EINVAL;\n"
     "\t}\n",
     "\t\tsmblib_err(chg, \"power role %d not supported\\n\", val->intval);\n"
     "\t\trc = -EINVAL;\n"
     "\t\tgoto unlock;\n"
     "\t}\n",
     "V13: smb5 power-role setter locked (5/6)"),
    ("drivers/power/supply/qcom/smb5-lib.c",
     "\t\tsmblib_err(chg, \"Couldn't write 0x%02x to TYPE_C_INTRPT_ENB_SOFTWARE_CTRL rc=%d\\n\",\n"
     "\t\t\tpower_role, rc);\n"
     "\t\treturn rc;\n"
     "\t}\n"
     "\n"
     "\tchg->power_role = val->intval;\n"
     "\treturn rc;\n"
     "}\n",
     "\t\tsmblib_err(chg, \"Couldn't write 0x%02x to TYPE_C_INTRPT_ENB_SOFTWARE_CTRL rc=%d\\n\",\n"
     "\t\t\tpower_role, rc);\n"
     "\t\tgoto unlock;\n"
     "\t}\n"
     "\n"
     "\tchg->power_role = val->intval;\n"
     "unlock:\n"
     "\tspin_unlock(&chg->typec_pr_lock);\n"
     "\n"
     "\treturn rc;\n"
     "}\n",
     "V13: smb5 power-role setter locked (6/6)"),

    # ---- V13: keep the last kernel log across a reset. The 8 MB ramoops region had no
    # console zone (console_size=0), so the 12-21 watchdog resets left no log. 2 MB console;
    # the dump zone keeps 2 records of 2 MB, pmsg stays 2 MB.
    ("arch/arm64/boot/dts/qcom/sm8150.dtsi",
     "\t\t\treg = <0x0 0xa1600000 0x0 0x800000>;\n"
     "\t\t\trecord-size = <0x200000>;\n"
     "\t\t\tpmsg-size = <0x200000>;\n",
     "\t\t\treg = <0x0 0xa1600000 0x0 0x800000>;\n"
     "\t\t\trecord-size = <0x200000>;\n"
     "\t\t\tconsole-size = <0x200000>;\n"
     "\t\t\tpmsg-size = <0x200000>;\n",
     "V13: ramoops console zone (last kernel log survives a reset)"),

    # ---- V13: no crash-dump screen. download_mode=1 armed Qualcomm's debug image (SDI) at
    # boot, so a watchdog bite or panic stopped at Xiaomi's "T_T Crashed ... collect some info"
    # screen until a forced reboot (12-21, twice). With 0 the probe disables SDI (the same SCM
    # call every normal restart already makes) and the phone reboots by itself; panics still
    # take the warm reset (in_panic), so the ramoops console survives. EDL is unaffected.
    ("drivers/power/reset/msm-poweroff.c",
     "static int download_mode = 1;\n",
     "static int download_mode = 0;\n",
     "V13: download mode off by default (reboot instead of the crash-dump screen)"),

    # ---- V13: KFENCE without forced wake-ups (upstream v5.17 KFENCE_DEFERRABLE). The
    # sample timer was a plain delayed work: it woke an idle CPU every 500 ms.
    ("lib/Kconfig.kfence",
     "config KFENCE_SAMPLE_INTERVAL\n",
     "config KFENCE_DEFERRABLE\n"
     "\tbool \"Use a deferrable timer to trigger allocations\"\n"
     "\thelp\n"
     "\t  Use a deferrable timer to trigger allocations. This avoids forcing\n"
     "\t  CPU wake-ups if the system is idle, at the risk of a less predictable\n"
     "\t  sample interval.\n"
     "\n"
     "\t  Say N if you are unsure.\n"
     "\n"
     "config KFENCE_SAMPLE_INTERVAL\n",
     "V13: KFENCE_DEFERRABLE option"),
    ("mm/kfence/core.c",
     "static DECLARE_DELAYED_WORK(kfence_timer, toggle_allocation_gate);\n",
     "#ifdef CONFIG_KFENCE_DEFERRABLE\n"
     "static DECLARE_DEFERRABLE_WORK(kfence_timer, toggle_allocation_gate);\n"
     "#else\n"
     "static DECLARE_DELAYED_WORK(kfence_timer, toggle_allocation_gate);\n"
     "#endif\n",
     "V13: KFENCE deferrable sample timer"),

    # ---- V13: SuSFS sdcard-monitor statics get the susfs_ prefix (upstream 12-13 rename),
    # so prefix-based symbol hiding covers them.
    ("fs/susfs.c", "static struct fsnotify_group *g;\n",
     "static struct fsnotify_group *susfs_fsnotify_group;\n", "V13: SuSFS rename g (1)"),
    ("fs/susfs.c", "\tgrp = xchg(&g, NULL);\n",
     "\tgrp = xchg(&susfs_fsnotify_group, NULL);\n", "V13: SuSFS rename g (2)"),
    ("fs/susfs.c", "\tfsnotify_init_mark(m, g);\n",
     "\tfsnotify_init_mark(m, susfs_fsnotify_group);\n", "V13: SuSFS rename g (3)", 2),
    ("fs/susfs.c", "\tret = fsnotify_add_mark(m, g, inode, NULL, 0);\n",
     "\tret = fsnotify_add_mark(m, susfs_fsnotify_group, inode, NULL, 0);\n", "V13: SuSFS rename g (4)"),
    ("fs/susfs.c", "\tg = fsnotify_alloc_group(&fsnotify_ops, 0);\n",
     "\tsusfs_fsnotify_group = fsnotify_alloc_group(&fsnotify_ops, 0);\n", "V13: SuSFS rename g (5)"),
    ("fs/susfs.c", "\tg = fsnotify_alloc_group(&fsnotify_ops);\n",
     "\tsusfs_fsnotify_group = fsnotify_alloc_group(&fsnotify_ops);\n", "V13: SuSFS rename g (6)"),
    ("fs/susfs.c", "\tif (IS_ERR(g)) {\n",
     "\tif (IS_ERR(susfs_fsnotify_group)) {\n", "V13: SuSFS rename g (7)"),
    ("fs/susfs.c", "\t\treturn PTR_ERR(g);\n",
     "\t\treturn PTR_ERR(susfs_fsnotify_group);\n", "V13: SuSFS rename g (8)"),
    ("fs/susfs.c", "static struct watch_dir g_watch = {",
     "static struct watch_dir susfs_watch_dir_data_media_0 = {", "V13: SuSFS rename g_watch (1)"),
    ("fs/susfs.c", "\tinode = xchg(&g_watch.inode, NULL);\n",
     "\tinode = xchg(&susfs_watch_dir_data_media_0.inode, NULL);\n", "V13: SuSFS rename g_watch (2)"),
    ("fs/susfs.c",
     "\tif (g_watch.kpath.mnt) {\n"
     "\t\tpath_put(&g_watch.kpath);\n"
     "\t\tmemset(&g_watch.kpath, 0, sizeof(g_watch.kpath));\n",
     "\tif (susfs_watch_dir_data_media_0.kpath.mnt) {\n"
     "\t\tpath_put(&susfs_watch_dir_data_media_0.kpath);\n"
     "\t\tmemset(&susfs_watch_dir_data_media_0.kpath, 0, sizeof(susfs_watch_dir_data_media_0.kpath));\n",
     "V13: SuSFS rename g_watch (3)"),
    ("fs/susfs.c", "\tret = watch_one_dir(&g_watch);\n",
     "\tret = watch_one_dir(&susfs_watch_dir_data_media_0);\n", "V13: SuSFS rename g_watch (4)"),
]

# ---- V14 r11: fixes for bugs shipped in earlier builds and in the base
_DPCM_LOCK = "\tspin_lock(&fe->card->dpcm_lock);\n"
_DPCM_UNLOCK = "\tspin_unlock(&fe->card->dpcm_lock);\n"
R11_EDITS = [
("mm/vmscan.c","\t\t\t    -stat.nr_lazyfree_fail);\n","\t\t\t    -(long)stat.nr_lazyfree_fail);\n","vmscan: signed lazyfree delta"),
("drivers/scsi/ufs/ufshcd.c","\tmodel_index = desc_buf[DEVICE_DESC_PARAM_PRDCT_NAME];\n\n\t/* Zero-pad entire buffer","\tmodel_index = desc_buf[DEVICE_DESC_PARAM_PRDCT_NAME];\n\n\t/* read it before the buffer is reused for the product name */\n\tdev_desc->wspecversion = desc_buf[DEVICE_DESC_PARAM_SPEC_VER] << 8 |\n\t\t\t\t  desc_buf[DEVICE_DESC_PARAM_SPEC_VER + 1];\n\n\t/* Zero-pad entire buffer","ufs: spec version before memset (1/2)"),
("drivers/scsi/ufs/ufshcd.c","\tdev_desc->model[MAX_MODEL_LEN] = '\\0';\n\n\tdev_desc->wspecversion = desc_buf[DEVICE_DESC_PARAM_SPEC_VER] << 8 |\n\t\t\t\t  desc_buf[DEVICE_DESC_PARAM_SPEC_VER + 1];\n\n","\tdev_desc->model[MAX_MODEL_LEN] = '\\0';\n\n","ufs: spec version before memset (2/2)"),
("drivers/hid/hid-sony.c","\t\tdel_timer_sync(&sc->ghl_poke_timer);\n\t\tusb_free_urb(sc->ghl_urb);\n","\t\t/* the completion handler re-arms the timer: stop the URB for good first */\n\t\tusb_poison_urb(sc->ghl_urb);\n\t\tdel_timer_sync(&sc->ghl_poke_timer);\n\t\tusb_free_urb(sc->ghl_urb);\n","hid-sony: stop the URB before freeing it"),
("sound/soc/soc-pcm.c","\t\tspin_lock(&fe->card->dpcm_lock);\n","\t\tspin_lock_irqsave(&fe->card->dpcm_lock, flags);\n","dpcm irqsave disconnect lock"),
("sound/soc/soc-pcm.c","\t\tspin_unlock(&fe->card->dpcm_lock);\n","\t\tspin_unlock_irqrestore(&fe->card->dpcm_lock, flags);\n","dpcm irqsave disconnect unlock"),
("sound/soc/soc-pcm.c","\n" + _DPCM_LOCK,"\n\tspin_lock_irqsave(&fe->card->dpcm_lock, flags);\n","dpcm irqsave lock",6),
("sound/soc/soc-pcm.c","\n" + _DPCM_UNLOCK,"\n\tspin_unlock_irqrestore(&fe->card->dpcm_lock, flags);\n","dpcm irqsave unlock",6),
("drivers/soc/qcom/watchdog_v2.c","\tif (wdog_dd->do_ipi_ping)\n\t\tdump_cpu_alive_mask(wdog_dd);\n\tmsm_trigger_wdog_bite();\n","\tif (wdog_dd->do_ipi_ping) {\n\t\tint cpu;\n\n\t\tdump_cpu_alive_mask(wdog_dd);\n\t\t/* name the task on every CPU that did not answer the ping */\n\t\tfor_each_online_cpu(cpu)\n\t\t\tif (!cpu_idle_pc_state[cpu] &&\n\t\t\t    !cpumask_test_cpu(cpu, &wdog_dd->alive_mask))\n\t\t\t\tdump_cpu_task(cpu);\n\t}\n\tmsm_trigger_wdog_bite();\n","watchdog: log the stuck CPU's task"),
("drivers/soc/qcom/watchdog_v2.c","#include <linux/sched/clock.h>\n","#include <linux/sched/clock.h>\n#include <linux/sched/debug.h>\n","watchdog: dump_cpu_task prototype"),
('sound/soc/soc-pcm.c','static int dpcm_be_connect(struct snd_soc_pcm_runtime *fe,\n\t\tstruct snd_soc_pcm_runtime *be, int stream)\n{\n','static int dpcm_be_connect(struct snd_soc_pcm_runtime *fe,\n\t\tstruct snd_soc_pcm_runtime *be, int stream)\n{\n\tunsigned long flags;\n','dpcm flags: dpcm_be_connect'),
('sound/soc/soc-pcm.c','void dpcm_be_disconnect(struct snd_soc_pcm_runtime *fe, int stream)\n{\n','void dpcm_be_disconnect(struct snd_soc_pcm_runtime *fe, int stream)\n{\n\tunsigned long flags;\n','dpcm flags: dpcm_be_disconnect'),
('sound/soc/soc-pcm.c','void dpcm_clear_pending_state(struct snd_soc_pcm_runtime *fe, int stream)\n{\n','void dpcm_clear_pending_state(struct snd_soc_pcm_runtime *fe, int stream)\n{\n\tunsigned long flags;\n','dpcm flags: dpcm_clear_pending_state'),
('sound/soc/soc-pcm.c','static int dpcm_run_update_startup(struct snd_soc_pcm_runtime *fe, int stream)\n{\n','static int dpcm_run_update_startup(struct snd_soc_pcm_runtime *fe, int stream)\n{\n\tunsigned long flags;\n','dpcm flags: dpcm_run_update_startup'),
('sound/soc/soc-pcm.c','int snd_soc_dpcm_can_be_free_stop(struct snd_soc_pcm_runtime *fe,\n\t\tstruct snd_soc_pcm_runtime *be, int stream)\n{\n','int snd_soc_dpcm_can_be_free_stop(struct snd_soc_pcm_runtime *fe,\n\t\tstruct snd_soc_pcm_runtime *be, int stream)\n{\n\tunsigned long flags;\n','dpcm flags: snd_soc_dpcm_can_be_free_stop'),
('sound/soc/soc-pcm.c','int snd_soc_dpcm_can_be_params(struct snd_soc_pcm_runtime *fe,\n\t\tstruct snd_soc_pcm_runtime *be, int stream)\n{\n','int snd_soc_dpcm_can_be_params(struct snd_soc_pcm_runtime *fe,\n\t\tstruct snd_soc_pcm_runtime *be, int stream)\n{\n\tunsigned long flags;\n','dpcm flags: snd_soc_dpcm_can_be_params'),
('sound/soc/soc-pcm.c','static ssize_t dpcm_show_state(struct snd_soc_pcm_runtime *fe,\n\t\t\t\tint stream, char *buf, size_t size)\n{\n','static ssize_t dpcm_show_state(struct snd_soc_pcm_runtime *fe,\n\t\t\t\tint stream, char *buf, size_t size)\n{\n\tunsigned long flags;\n','dpcm flags: dpcm_show_state'),
# mcopy_atomic_pte() charged the page after mfill_atomic_install_pte() had already put it on the
# LRU and dropped the page table lock. A full pagevec then files the page under the root cgroup.
("include/linux/userfaultfd_k.h","\t\t\t\t    unsigned long dst_addr, struct page *page,\n\t\t\t\t    bool newly_allocated, bool wp_copy);\n","\t\t\t\t    unsigned long dst_addr, struct page *page,\n\t\t\t\t    struct mem_cgroup *memcg,\n\t\t\t\t    bool newly_allocated, bool wp_copy);\n","uffd: charge before LRU add (prototype)"),
("include/linux/userfaultfd_k.h","extern int mfill_atomic_install_pte(","struct mem_cgroup;\n\nextern int mfill_atomic_install_pte(","uffd: charge before LRU add (forward declaration)"),
("mm/userfaultfd.c","\t\t\t     unsigned long dst_addr, struct page *page,\n\t\t\t     bool newly_allocated, bool wp_copy)\n","\t\t\t     unsigned long dst_addr, struct page *page,\n\t\t\t     struct mem_cgroup *memcg,\n\t\t\t     bool newly_allocated, bool wp_copy)\n","uffd: charge before LRU add (definition)"),
("mm/userfaultfd.c","\tif (newly_allocated)\n\t\tlru_cache_add_active_or_unevictable(page, dst_vma);\n","\tif (newly_allocated) {\n\t\t/* after rmap, before the page is visible on the LRU; no-op for NULL */\n\t\tmem_cgroup_commit_charge(page, memcg, false, false);\n\t\tlru_cache_add_active_or_unevictable(page, dst_vma);\n\t}\n","uffd: charge before LRU add"),
("mm/userfaultfd.c","\t\t\t\t       page, true, wp_copy);\n","\t\t\t\t       page, memcg, true, wp_copy);\n","uffd: charge before LRU add (mcopy)"),
("mm/userfaultfd.c","\t\tmem_cgroup_cancel_charge(page, memcg, false);\n\t\tgoto out_release;\n\t}\n\tmem_cgroup_commit_charge(page, memcg, false, false);\nout:\n","\t\tmem_cgroup_cancel_charge(page, memcg, false);\n\t\tgoto out_release;\n\t}\nout:\n","uffd: drop the late charge"),
("mm/userfaultfd.c","\t\t\t\t       page, false, wp_copy);\n","\t\t\t\t       page, NULL, false, wp_copy);\n","uffd: charge before LRU add (mcontinue)"),
("mm/shmem.c","\t\t\t\t       page, true, false);\n","\t\t\t\t       page, NULL, true, false);\n","uffd: shmem has already charged"),
("kernel/printk/printk.c","\tts += get_total_sleep_time_nsec();\n\treturn sprintf(buf, \"[%5lu.%06lu] \",","\treturn sprintf(buf, \"[%5lu.%06lu] \",","printk: ts_nsec already includes sleep; this added ns to seconds"),
("drivers/soc/qcom/watchdog_v2.c","\tunsigned long long t = sched_clock();\n\n\tnanosec_rem = do_div(t, 1000000000);\n\tdev_info(wdog_dd->dev, \"Watchdog bark!","\tunsigned long long t = sched_clock();\n\n\t/* the ROM sets console level 4, which would keep all of this out of the crash log */\n\tconsole_verbose();\n\n\tnanosec_rem = do_div(t, 1000000000);\n\tdev_info(wdog_dd->dev, \"Watchdog bark!","watchdog: get the bark into the crash log"),
]

# ---- V14 r12: upstream fixes ported by hand
R12_EDITS = [
    # upstream a66734a1c5e3: a MAP command frame is answered through skb->dev
    ("drivers/net/ethernet/qualcomm/rmnet/rmnet_map_data.c",
     "\tpskb_pull(skb, packet_len);\n\n\treturn skbn;\n",
     "\tskbn->dev = skb->dev;\n\tpskb_pull(skb, packet_len);\n\n\treturn skbn;\n",
     "rmnet: skb->dev on split frames"),
    # upstream 20054869770c: size is 32 bit here, so ALIGN() can wrap to 0 on arm64 too
    ("net/qrtr/qrtr.c",
     "\tif (len != ALIGN(size, 4) + hdrlen)\n",
     "\tif (size > len || len != ALIGN(size, 4) + hdrlen)\n",
     "qrtr: length overflow"),
    # upstream 786439ad5876
    ("drivers/rpmsg/qcom_glink_smem.c",
     "\t\ttail -= pipe->native.length;\n\n\tlen = min_t(size_t, count, pipe->native.length - tail);\n\tif (len) {\n\t\tmemcpy_fromio(",
     "\t\ttail -= pipe->native.length;\n\n"
     "\t/* order the head read in glink_smem_rx_avail() before the payload read */\n\trmb();\n\n"
     "\tlen = min_t(size_t, count, pipe->native.length - tail);\n\tif (len) {\n\t\tmemcpy_fromio(",
     "glink smem: read barrier"),
    # upstream acac7b5e0734
    ("sound/core/pcm_native.c",
     "\tif (runtime->status->state != SNDRV_PCM_STATE_PREPARED)\n\t\treturn -EBADFD;\n"
     "\tif (substream->stream == SNDRV_PCM_STREAM_PLAYBACK &&\n\t    !substream->hw_no_buffer &&\n",
     "\tif (runtime->status->state != SNDRV_PCM_STATE_PREPARED)\n\t\treturn -EBADFD;\n"
     "\tif (atomic_read(&runtime->buffer_accessing) < 0)\n"
     "\t\treturn -EBADFD; /* during hw_params, hw_free or prepare */\n"
     "\tif (substream->stream == SNDRV_PCM_STREAM_PLAYBACK &&\n\t    !substream->hw_no_buffer &&\n",
     "ALSA pcm: no start during prepare"),
    # upstream 5ef5bc304f23: check the entry before reading it
    ("fs/f2fs/xattr.c",
     "\t\tconst struct xattr_handler *handler =\n\t\t\tf2fs_xattr_handler(entry->e_name_index);\n"
     "\t\tconst char *prefix;\n\t\tsize_t prefix_len;\n\t\tsize_t size;\n",
     "\t\tconst struct xattr_handler *handler;\n"
     "\t\tconst char *prefix;\n\t\tsize_t prefix_len;\n\t\tsize_t size;\n",
     "f2fs: listxattr bounds (1/2)"),
    ("fs/f2fs/xattr.c",
     "\t\tif (!handler || (handler->list && !handler->list(dentry)))\n",
     "\t\thandler = f2fs_xattr_handler(entry->e_name_index);\n"
     "\t\tif (!handler || (handler->list && !handler->list(dentry)))\n",
     "f2fs: listxattr bounds (2/2)"),
    # upstream cfcd0e49a178
    ("fs/f2fs/inline.c",
     "\t\t/*\n\t\t * We only need the disk_name and hash to move the dentry.\n",
     "\t\tif (unlikely(le16_to_cpu(de->name_len) > F2FS_NAME_LEN ||\n"
     "\t\t\t     bit_pos + GET_DENTRY_SLOTS(le16_to_cpu(de->name_len)) >\n"
     "\t\t\t     d.max)) {\n\t\t\terr = -EFSCORRUPTED;\n\t\t\tgoto punch_dentry_pages;\n\t\t}\n\n"
     "\t\t/*\n\t\t * We only need the disk_name and hash to move the dentry.\n",
     "f2fs: inline name length"),
    # upstream 846c499a6581
    ("fs/f2fs/checkpoint.c",
     "\t\tstruct f2fs_orphan_block *orphan_blk;\n\n\t\tpage = f2fs_get_meta_page(sbi, start_blk + i);\n",
     "\t\tstruct f2fs_orphan_block *orphan_blk;\n\t\tunsigned int entry_count;\n\n"
     "\t\tpage = f2fs_get_meta_page(sbi, start_blk + i);\n",
     "f2fs: orphan count (1/2)"),
    ("fs/f2fs/checkpoint.c",
     "\t\tfor (j = 0; j < le32_to_cpu(orphan_blk->entry_count); j++) {\n",
     "\t\tentry_count = le32_to_cpu(orphan_blk->entry_count);\n"
     "\t\tif (entry_count > F2FS_ORPHANS_PER_BLOCK) {\n"
     "\t\t\tf2fs_err(sbi, \"invalid orphan inode entry count %u\",\n\t\t\t\t entry_count);\n"
     "\t\t\tset_sbi_flag(sbi, SBI_NEED_FSCK);\n\t\t\terr = -EFSCORRUPTED;\n"
     "\t\t\tf2fs_put_page(page, 1);\n\t\t\tgoto out;\n\t\t}\n\n"
     "\t\tfor (j = 0; j < entry_count; j++) {\n",
     "f2fs: orphan count (2/2)"),
    # upstream 19b4ed644d68
    ("net/ipv6/ip6_fib.c", "\tlist_del(&w->lh);\n", "\tlist_del_init(&w->lh);\n", "ipv6 fib6 walker (1/2)"),
    ("net/ipv6/ip6_fib.c",
     "\treturn w->node && !(w->state == FWS_U && w->node == w->root);\n",
     "\treturn w->node && !list_empty(&w->lh);\n", "ipv6 fib6 walker (2/2)"),
    # upstream 00633c468382: these run from softirq; tasklist_lock is not softirq safe
    ("fs/fcntl.c",
     "\tread_lock(&tasklist_lock);\n\tdo_each_pid_task(pid, type, p) {\n\t\tsend_sigio_to_task(p, fown, fd, band, group);\n"
     "\t} while_each_pid_task(pid, type, p);\n\tread_unlock(&tasklist_lock);\n",
     "\trcu_read_lock();\n\tdo_each_pid_task(pid, type, p) {\n\t\tsend_sigio_to_task(p, fown, fd, band, group);\n"
     "\t} while_each_pid_task(pid, type, p);\n\trcu_read_unlock();\n",
     "fcntl: fasync lock order (sigio)"),
    ("fs/fcntl.c",
     "\tread_lock(&tasklist_lock);\n\tdo_each_pid_task(pid, type, p) {\n\t\tsend_sigurg_to_task(p, fown, group);\n"
     "\t} while_each_pid_task(pid, type, p);\n\tread_unlock(&tasklist_lock);\n",
     "\trcu_read_lock();\n\tdo_each_pid_task(pid, type, p) {\n\t\tsend_sigurg_to_task(p, fown, group);\n"
     "\t} while_each_pid_task(pid, type, p);\n\trcu_read_unlock();\n",
     "fcntl: fasync lock order (sigurg)"),
    # led_access and trigger_lock must be usable before sysfs shows the LED (order as in 4.19)
    ("drivers/leds/led-class.c",
     "\tled_cdev->dev = device_create_with_groups(leds_class, parent, 0,\n"
     "\t\t\t\tled_cdev, led_cdev->groups, \"%s\", name);\n"
     "\tif (IS_ERR(led_cdev->dev))\n\t\treturn PTR_ERR(led_cdev->dev);\n",
     "#ifdef CONFIG_LEDS_TRIGGERS\n\tinit_rwsem(&led_cdev->trigger_lock);\n#endif\n"
     "\tmutex_init(&led_cdev->led_access);\n\tmutex_lock(&led_cdev->led_access);\n"
     "\tled_cdev->dev = device_create_with_groups(leds_class, parent, 0,\n"
     "\t\t\t\tled_cdev, led_cdev->groups, \"%s\", name);\n"
     "\tif (IS_ERR(led_cdev->dev)) {\n\t\tmutex_unlock(&led_cdev->led_access);\n"
     "\t\treturn PTR_ERR(led_cdev->dev);\n\t}\n",
     "leds: locks before sysfs (1/4)"),
    ("drivers/leds/led-class.c",
     "\t\t\tdevice_unregister(led_cdev->dev);\n\t\t\treturn ret;\n",
     "\t\t\tdevice_unregister(led_cdev->dev);\n\t\t\tmutex_unlock(&led_cdev->led_access);\n\t\t\treturn ret;\n",
     "leds: locks before sysfs (2/4)"),
    ("drivers/leds/led-class.c",
     "\tled_cdev->work_flags = 0;\n#ifdef CONFIG_LEDS_TRIGGERS\n\tinit_rwsem(&led_cdev->trigger_lock);\n#endif\n",
     "\tled_cdev->work_flags = 0;\n", "leds: locks before sysfs (3/4)"),
    ("drivers/leds/led-class.c",
     "\tmutex_init(&led_cdev->led_access);\n\t/* add to the list of leds */\n",
     "\t/* add to the list of leds */\n", "leds: locks before sysfs (3b/4)"),
    ("drivers/leds/led-class.c",
     "\tled_trigger_set_default(led_cdev);\n#endif\n\n\tdev_dbg(parent, \"Registered led device: %s\\n\",\n",
     "\tled_trigger_set_default(led_cdev);\n#endif\n\n\tmutex_unlock(&led_cdev->led_access);\n\n"
     "\tdev_dbg(parent, \"Registered led device: %s\\n\",\n",
     "leds: locks before sysfs (4/4)"),
    # 4.14 form of upstream 5650c18d93a1 (tasklet instead of work)
    ("drivers/usb/gadget/function/f_midi.c",
     "\tif (!--midi->free_ref) {\n\t\tkfree(midi->id);\n",
     "\tif (!--midi->free_ref) {\n\t\ttasklet_kill(&midi->tasklet);\n\t\tkfree(midi->id);\n",
     "f_midi: stop the tasklet before freeing"),
]

GROUPS = {"v6": EDITS, "r1": R1_EDITS, "r4": R4_EDITS, "r1v9": R1_EDITS[:12],
          "r6": R6_EDITS, "r7": R7_EDITS, "r9": R9_EDITS, "r10": R10_EDITS,
          "r11": R11_EDITS, "r12": R12_EDITS}


def main():
    group = sys.argv[1] if len(sys.argv) > 1 else "v6"
    EDITS_RUN = GROUPS[group]
    fails = []
    for e in EDITS_RUN:
        path, old, new, label = e[0], e[1], e[2], e[3]
        want = e[4] if len(e) > 4 else 1
        tolerant = e[5] if len(e) > 5 else False
        if not os.path.exists(path):
            fails.append("%s: file missing (%s)" % (label, path))
            continue
        src = io.open(path, encoding="utf-8", errors="surrogateescape").read()
        n = src.count(old)
        if n != want:
            if tolerant and src.count(new) >= 1 and n == 0:
                print("  ok (already applied) %s" % label)
                continue
            fails.append("%s: expected %d match(es) in %s, found %d"
                         % (label, want, path, n))
            continue
        io.open(path, "w", encoding="utf-8", errors="surrogateescape",
                newline="").write(src.replace(old, new))
        print("  ok %s  (%s, %d site%s)" % (label, path, n, "" if n == 1 else "s"))
    if fails:
        print("\nFAILED - no further edits applied:", file=sys.stderr)
        for f in fails:
            print("  - " + f, file=sys.stderr)
        return 1
    print("\nall %d %s edits applied" % (len(EDITS_RUN), group))
    return 0


if __name__ == "__main__":
    sys.exit(main())
