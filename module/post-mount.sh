#!/system/bin/sh
# 兜底：若 post-fs-data 早于 NoMount 的 module load --all，挂载后再校正一次

MODDIR=${0%/*}
NM=/data/adb/modules/nomount/bin/nm
SRC="$MODDIR/product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk"
[ -f "$SRC" ] || SRC="$MODDIR/system/product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk"
V=/product/priv-app/MIUIPackageInstaller

[ -x "$NM" ] || exit 0
[ -f "$MODDIR/skip_mount" ] && exit 0
[ -f "$SRC" ] || exit 0

"$NM" rule del "$V/MIUIPackageInstaller.apk" >/dev/null 2>&1
"$NM" rule add --whiteout "$V/MIUIPackageInstaller.apk" >/dev/null 2>&1
"$NM" rule add "$V/InstallerX.apk" "$SRC" >/dev/null 2>&1
exit 0
