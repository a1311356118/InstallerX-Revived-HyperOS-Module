#!/system/bin/sh
# 每次开机完成都会执行（不再自删）：
# 幂等启用主用户 0 的 LauncherAlias 图标（XSpace/分身保持默认不显示），
# 并回写模块描述为“已生效/未生效”。这样即使中途卸载再重装元模块，重启后图标也会自动恢复。
MODDIR=${0%/*}
. "$MODDIR/common.sh" 2>/dev/null || exit 0
ix_post_boot "$MODDIR"
exit 0
