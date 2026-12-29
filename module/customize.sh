SKIPUNZIP=0

# 刷入前自检 + 校验 + 重启前必要提示（只提示，不阻断安装）
# 依赖安装器提供的 ui_print / set_perm_recursive / abort（KernelSU / APatch / Magisk 均有）

IX_DIR=${MODPATH:-/data/adb/modules_update/InstallX_HyperOS}
IX_SELF_DIR=${0%/*}
[ -f "$IX_SELF_DIR/common.sh" ] && . "$IX_SELF_DIR/common.sh"
[ -f "$IX_DIR/common.sh" ] && [ "$IX_SELF_DIR" != "$IX_DIR" ] && . "$IX_DIR/common.sh"
type ix_ui >/dev/null 2>&1 || ix_ui() { echo "$1"; }

# 版面常量 IX_TITLE / IX_BAR 来自 common.sh（标题 50 列，分隔线 50 列）
[ -n "${IX_TITLE:-}" ] || IX_TITLE="*************** InstallerX Revived ***************"
[ -n "${IX_BAR:-}" ] || IX_BAR="**************************************************"

# 安装失败：完整回退（abort 由管理器定义，会清理 $MODPATH 与 ${TMPDIR} 并 exit 1，
# 管理器不会把本次内容落到已安装模块目录；已装版本不受影响）
ix_fail() {
  ix_ui " "
  ix_ui "$IX_BAR"
  ix_ui " "
  if type abort >/dev/null 2>&1; then
    abort "! $1（安装已中止并回退，现有模块不受影响）"
  fi
  ix_ui "! $1"
  ix_ui "! 安装已中止并回退，现有模块不受影响"
  rm -rf "$IX_DIR" 2>/dev/null
  exit 1
}

# ---- 1. 安装前自检 ----
ix_manager
ix_scan_metamodules

ix_ui " "
ix_ui " "
ix_ui "$IX_TITLE"
ix_ui " "
ix_ui "- 管理器: ${IX_MGR}"
ix_print_metamodules

if [ "${IX_NEED_MM:-0}" = "1" ] && [ "${IX_ACTIVE_N:-0}" -eq 0 ]; then
  ix_ui "! 未启用元模块：本管理器无内置挂载，模块不会生效"
  ix_ui "! 请启用一个元模块：NoMount / Magic Mount-rs 等"
elif [ "${IX_ACTIVE_N:-0}" -gt 1 ]; then
  ix_ui "! 启用了 ${IX_ACTIVE_N} 个元模块（只能一个），请禁用多余的"
fi
case "${IX_ACTIVE_IDS:-}" in
  *nomount*)
    if [ -f /data/adb/nomount/disable ]; then
      ix_ui "! NoMount 处于禁用/安全模式，请先恢复它"
    elif ix_nomount_failed; then
      ix_ui "! NoMount 上次启动失败已被自动禁用，请查内核/LKM"
    fi
    ;;
esac
[ -n "${IX_MM_LINK:-}" ] && ix_ui "- metamodule -> ${IX_MM_LINK}"

# ---- 2. 安装校验（管理器已把 zip 解到 ${MODPATH}；这里只校验 + 设权限） ----
IX_APK="$IX_DIR/system/product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk"
if [ ! -f "$IX_APK" ]; then
  ix_fail "模块包内缺少 InstallerX APK"
fi
if [ ! -s "$IX_APK" ]; then
  ix_fail "InstallerX APK 大小为 0（文件损坏）"
fi
if ! type set_perm_recursive >/dev/null 2>&1; then
  ix_fail "安装环境缺少 set_perm_recursive"
fi

for IX_P in "$IX_DIR/system/product" "$IX_DIR/product"; do
  [ -d "$IX_P" ] && set_perm_recursive "$IX_P" 0 0 0755 0644
done

# ---- 3. 重启前必要提示（精简） ----
ix_ui " "
ix_ui "- 安装完成：重启后生效（替换系统默认安装器）"
ix_ui "- 重启后在模块页看状态，或点 Action 查看诊断"
ix_ui "- 日志目录: ${IX_LOG_DIR}"
ix_ui " "
ix_ui "$IX_BAR"
ix_ui " "
ix_ui " "

# 落盘自检（模块专属数据目录，覆盖写只留最近一次，供 Action 回显）
mkdir -p "$IX_LOG_DIR" 2>/dev/null
{
  echo "[customize] $(date)"
  echo "manager=${IX_MGR}"
  echo "need_metamodule=${IX_NEED_MM}"
  echo "active_metamodules=${IX_ACTIVE_N}"
  echo "active_ids=${IX_ACTIVE_IDS}"
  echo "disabled_metamodules=${IX_DISABLED_LIST}"
} > "$IX_INSTALL_LOG" 2>/dev/null
true
