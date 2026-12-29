#!/system/bin/sh
# 每次开机执行（不再自删）：
# 1) 每个模块版本首次开机、或上次开机检测到未生效（例如中途卸载过元模块）时，
#    清一次解析缓存，让重新挂载后的系统安装器能被重新解析；
# 2) Magisk 没有 boot-completed 阶段，由本脚本等待系统启动完成后补做图标启用与状态回写。
MODDIR=${0%/*}
. "$MODDIR/common.sh" 2>/dev/null || exit 0
ix_manager

VER="$(sed -n 's/^version=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1 | tr -d ' \r')"
MARK="/data/adb/InstallX_HyperOS/.cache_cleared_${VER:-0}"
LAST="/data/adb/InstallX_HyperOS/.last_effective"
NEED_CLEAR=0
if [ ! -f "$MARK" ]; then
  NEED_CLEAR=1
elif [ -f "$LAST" ] && [ "$(cat "$LAST" 2>/dev/null)" != "1" ]; then
  NEED_CLEAR=1
fi
if [ "$NEED_CLEAR" = "1" ]; then
  rm -rf /data/system/package_cache/* 2>/dev/null
  mkdir -p /data/adb/InstallX_HyperOS 2>/dev/null
  : > "$MARK" 2>/dev/null
fi

case "$IX_MGR" in
  Magisk*|未知*)
    (
      i=0
      while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 180 ]; do
        sleep 1
        i=$((i + 1))
      done
      ix_post_boot "$MODDIR"
    ) >/dev/null 2>&1 < /dev/null &
    ;;
esac
exit 0
