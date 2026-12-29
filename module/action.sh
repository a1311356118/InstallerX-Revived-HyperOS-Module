#!/system/bin/sh
# Action：先自检（管理器/元模块状态），再尝试打开安装器设置页；
# 打不开或未生效时，输出对应元模块的定向诊断与最近一次刷入自检信息。

MODDIR=${0%/*}
. "$MODDIR/common.sh" 2>/dev/null || exit 0
PKG=$IX_PKG
ACT=$PKG/com.rosan.installer.ui.activity.SettingsActivity

ix_manager
ix_scan_metamodules
ix_effective "$MODDIR"

# ---- 1. 先自检 ----
echo " "
echo " "
echo "$IX_TITLE"
echo " "
echo "- 管理器: ${IX_MGR}"
ix_print_metamodules
[ -n "${IX_MM_LINK:-}" ] && echo "- metamodule -> ${IX_MM_LINK}"
M=$MODDIR
[ -f "$M/disable" ] && echo "! 本模块已被禁用（模块目录存在 disable）"
[ -f "$M/remove" ] && echo "! 本模块已标记待删除（模块目录存在 remove）"
[ -f "$M/skip_mount" ] && echo "! 存在 skip_mount（本模块可能被跳过挂载）"
if [ "${IX_NEED_MM:-0}" = "1" ] && [ "${IX_ACTIVE_N:-0}" -eq 0 ]; then
  echo "! 未启用元模块：本管理器无内置挂载，模块不会生效"
elif [ "${IX_ACTIVE_N:-0}" -gt 1 ]; then
  echo "! 启用了 ${IX_ACTIVE_N} 个元模块（只能一个），请禁用多余的"
fi
case "${IX_ACTIVE_IDS:-}" in
  *nomount*)
    if [ -f /data/adb/nomount/disable ]; then
      echo "! NoMount 处于禁用/安全模式，请先恢复它"
    elif ix_nomount_failed; then
      echo "! NoMount 上次启动失败已被自动禁用，请查内核/LKM"
    fi
    ;;
esac
if [ "$IX_EFFECTIVE" = "1" ]; then
  echo "- 状态: 😋已生效（系统安装器版本 ${IX_CURVER}）"
else
  echo "! 状态: 🧐未生效（系统 ${IX_CURVER:-未知}）"
  echo "  本模块 ${IX_MODVER:-未知}"
fi
if [ -f "$IX_LOG_DIR/launcher_alias.log" ]; then
  IX_LAST="$(grep '\[post-boot\]' "$IX_LOG_DIR/launcher_alias.log" 2>/dev/null | tail -n 1)"
  [ -n "$IX_LAST" ] && echo "- 最近开机: $(printf '%s\n' "$IX_LAST" | sed 's/^\[post-boot\] //; s/ effective=.*//')"
fi
echo "- 日志目录: ${IX_LOG_DIR}"
echo " "
echo "$IX_BAR"
echo " "

# ---- 2. 尝试打开 ----
OUT="$(am start -n "$ACT" 2>&1)"
RC=$?
echo "$OUT"

FAIL=0
[ "$RC" -ne 0 ] && FAIL=1
case "$OUT" in
  *Error*|*Exception*|*"does not exist"*|*"Unable to find explicit"*) FAIL=1 ;;
esac

if [ "$FAIL" -eq 1 ] || [ "$IX_EFFECTIVE" != "1" ]; then
  echo
  echo "最近一次刷入自检:"
  if [ -f "$IX_INSTALL_LOG" ]; then
    sed 's/^/  /' "$IX_INSTALL_LOG" 2>/dev/null
  else
    echo "  （无 ${IX_INSTALL_LOG}）"
  fi
  echo "元模块检查:"
  ix_mm_diag
  echo "建议: 启用元模块后重启，并确认本模块未被禁用。"
  exit 1
fi
exit "$RC"
