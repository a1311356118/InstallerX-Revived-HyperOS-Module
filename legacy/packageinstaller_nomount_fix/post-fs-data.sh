#!/system/bin/sh
# InstallerX Revived + NoMount v2.4.0 修复
# NoMount 对 /product 下同名替换 apk 会产生重复 readdir 条目，PMS 解析失败，安装器包消失。
# 绕法：whiteout 掉系统原 MIUIPackageInstaller.apk，再用新文件名 InstallerX.apk 注入模块 apk。
# 只用 NoMount 引擎（nm CLI），不建立任何 mount。

MODDIR=${0%/*}
NM=/data/adb/modules/nomount/bin/nm
SRC=/data/adb/modules/packageinstaller/product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk
V=/product/priv-app/MIUIPackageInstaller
LOG=/data/adb/InstallX_HyperOS/logs/packageinstaller_nomount_fix.log

[ -x "$NM" ] || exit 0
[ -f "$SRC" ] || exit 0

"$NM" rule del "$V/MIUIPackageInstaller.apk" >/dev/null 2>&1
"$NM" rule add --whiteout "$V/MIUIPackageInstaller.apk" >/dev/null 2>&1
"$NM" rule add "$V/InstallerX.apk" "$SRC" >/dev/null 2>&1

mkdir -p /data/adb/InstallX_HyperOS/logs 2>/dev/null
{
    echo "[post-fs-data] $(date)";
    ls -l "$V" 2>&1 | grep -E "APK|apk";
} >> "$LOG" 2>&1
exit 0
