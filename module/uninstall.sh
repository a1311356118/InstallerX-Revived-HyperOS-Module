#!/system/bin/sh
# 卸载清理。KernelSU/APatch 在下次开机的 post-fs-data 阶段执行本脚本，此时 system_server 未就绪，
# pm clear 调不通，所以这里直接删除本包的数据目录、dexopt profile、解析缓存与模块自建文件。

PKG=com.miui.packageinstaller
DATA_DIR=/data/adb/InstallX_HyperOS

# 1) 本包数据目录（所有用户：主用户 0、XSpace/分身 999 等）
for u in /data/user/* /data/user_de/*; do
    [ -d "$u/$PKG" ] && rm -rf "$u/$PKG"
done

# 2) dexopt profile
for d in /data/misc/profiles/cur/*/"$PKG"; do
    [ -d "$d" ] && rm -rf "$d"
done
rm -rf "/data/misc/profiles/ref/$PKG"

# 3) 解析包缓存（只清本包条目，不动其它应用）
rm -f /data/system/package_cache/*/MIUIPackageInstaller* 2>/dev/null

# 4) 模块专属数据目录：日志、缓存清理标记（只删本模块自己的 /data/adb/InstallX_HyperOS）
rm -rf "$DATA_DIR" 2>/dev/null

# 5) 复位 LauncherAlias 的组件启用记录：post-fs-data 阶段 pm 不可用，
#    挂一次性 service.d 脚本，开机完成后对 user 0 / 999 调 default-state 再自删。
mkdir -p /data/adb/service.d
cat > /data/adb/service.d/installx_launcher_alias_reset.sh <<'EOF'
#!/system/bin/sh
(
    i=0
    while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 120 ]; do
        sleep 1
        i=$((i + 1))
    done
    for u in 0 999; do
        pm default-state --user "$u" com.miui.packageinstaller/com.rosan.installer.ui.activity.LauncherAlias >/dev/null 2>&1
    done
    rm -f "$0"
) >/dev/null 2>&1 < /dev/null &
exit 0
EOF
chmod 0755 /data/adb/service.d/installx_launcher_alias_reset.sh
exit 0
