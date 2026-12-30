#!/system/bin/sh
# InstallerX Revived For HyperOS 公共函数（customize.sh / action.sh / boot-completed.sh 共用）
# 只读检测：识别管理器与元模块状态，不写系统、不改配置。

# 模块专属数据/日志目录（不放在 /data/local/tmp 公共临时区，也不放 /data/adb/modules/<id>：
# KSU 更新模块时会用 modules_update 整目录替换，刷入期新建会冲突；卸载时整删本目录）
IX_MODID=InstallX_HyperOS
IX_DATA_DIR=/data/adb/$IX_MODID
IX_LOG_DIR=$IX_DATA_DIR/logs
IX_INSTALL_LOG=$IX_LOG_DIR/install.log
IX_PKG=com.miui.packageinstaller

# 版面：标题 15+20+15=50 列，分隔线 50 列（略宽于最长正文 48 列，且不超过管理器 52 列宽度）
IX_TITLE="*************** InstallerX Revived ***************"
IX_BAR="**************************************************"

ix_ui() {
  if type ui_print >/dev/null 2>&1; then
    ui_print "$1"
  else
    echo "$1"
  fi
}

# 识别管理器：IX_MGR / IX_NEED_MM（1=该版本无内置挂载，必须靠元模块）
ix_manager() {
  IX_MGR="未知管理器"
  IX_NEED_MM=0
  if [ "$KSU" = "true" ] || [ -d /data/adb/ksu ]; then
    IX_MGR="KernelSU ${KSU_VER:-}"
    if [ "${KSU_VER_CODE:-0}" -ge 30000 ] 2>/dev/null; then
      IX_NEED_MM=1
    fi
  elif [ "$APATCH" = "true" ] || [ -d /data/adb/ap ]; then
    IX_MGR="APatch ${APATCH_VER:-}"
    if [ "${APATCH_VER_CODE:-0}" -ge 11219 ] 2>/dev/null; then
      IX_NEED_MM=1
    fi
  elif [ -n "${MAGISK_VER:-}" ] || command -v magisk >/dev/null 2>&1 || [ -d /data/adb/magisk ]; then
    IX_MGR="Magisk ${MAGISK_VER:-}"
  fi
}

# 扫描已启用/已禁用的元模块（module.prop 中 metamodule=1/true）
ix_scan_metamodules() {
  IX_ACTIVE_N=0
  IX_ACTIVE_LIST=""
  IX_ACTIVE_IDS=""
  IX_DISABLED_LIST=""
  for IX_P in /data/adb/modules/*/module.prop; do
    [ -f "$IX_P" ] || continue
    IX_MM_FLAG="$(sed -n 's/^metamodule=//p' "$IX_P" 2>/dev/null | head -n 1 | tr -d ' \r')"
    case "$IX_MM_FLAG" in
      1|true|TRUE|True) ;;
      *) continue ;;
    esac
    IX_D="${IX_P%/module.prop}"
    IX_ID="$(sed -n 's/^id=//p' "$IX_P" 2>/dev/null | head -n 1 | tr -d ' \r')"
    IX_NAME="$(sed -n 's/^name=//p' "$IX_P" 2>/dev/null | head -n 1 | tr -d '\r')"
    IX_VER="$(sed -n 's/^version=//p' "$IX_P" 2>/dev/null | head -n 1 | tr -d ' \r')"
    [ -n "$IX_ID" ] || IX_ID="unknown"
    if [ -f "$IX_D/disable" ] || [ -f "$IX_D/remove" ]; then
      IX_DISABLED_LIST="${IX_DISABLED_LIST} ${IX_ID}"
    else
      IX_LINE="${IX_ID}|${IX_NAME:-$IX_ID}|${IX_VER:-?}"
      if [ -z "$IX_ACTIVE_LIST" ]; then
        IX_ACTIVE_LIST="$IX_LINE"
      else
        IX_ACTIVE_LIST="${IX_ACTIVE_LIST}
${IX_LINE}"
      fi
      IX_ACTIVE_IDS="${IX_ACTIVE_IDS} ${IX_ID}"
      IX_ACTIVE_N=$((IX_ACTIVE_N + 1))
    fi
  done
  IX_MM_LINK=""
  if [ -L /data/adb/metamodule ]; then
    IX_MM_LINK="$(readlink -f /data/adb/metamodule 2>/dev/null || readlink /data/adb/metamodule 2>/dev/null)"
  elif [ -d /data/adb/metamodule ]; then
    IX_MM_LINK="/data/adb/metamodule"
  fi
}

ix_print_metamodules() {
  if [ "${IX_ACTIVE_N:-0}" -eq 0 ]; then
    if [ "${IX_NEED_MM:-0}" = "1" ]; then
      ix_ui "- 元模块: 未检测到（无内置挂载，必须启用元模块）"
    else
      ix_ui "- 元模块: 未使用（管理器内置挂载）"
    fi
    [ -n "${IX_DISABLED_LIST:-}" ] && ix_ui "- 已安装但被禁用:${IX_DISABLED_LIST}"
  elif [ "${IX_ACTIVE_N:-0}" -eq 1 ]; then
    printf '%s\n' "$IX_ACTIVE_LIST" | while IFS='|' read -r IX_L_ID IX_L_NAME IX_L_VER; do
      ix_ui "- 元模块: ${IX_L_NAME} (${IX_L_ID} ${IX_L_VER})"
    done
  else
    ix_ui "- 元模块: ${IX_ACTIVE_N} 个已启用（只能启用一个）"
    printf '%s\n' "$IX_ACTIVE_LIST" | while IFS='|' read -r IX_L_ID IX_L_NAME IX_L_VER; do
      ix_ui "  - ${IX_L_NAME} (${IX_L_ID} ${IX_L_VER})"
    done
  fi
}

ix_nomount_failed() {
  [ -f /data/adb/modules/nomount/module.prop ] || return 1
  case "$(sed -n 's/^description=//p' /data/adb/modules/nomount/module.prop 2>/dev/null | head -n 1)" in
    *"❌"*|*"🚨"*) return 0 ;;
  esac
  return 1
}

# 对比模块自身 version 与系统当前 com.miui.packageinstaller 的 versionName
# 模块版本可为 <上游tag>-<label>（如 26.12.02dca3c-FixMount），APK versionName 只有上游 tag，
# 因此按前缀匹配：系统版本等于模块版本，或等于模块版本去掉 -后缀 后的基版本，都算已生效。
# 参数：模块目录（含 module.prop）；结果：IX_MODVER / IX_CURVER / IX_EFFECTIVE(1|0)
ix_effective() {
  IX_MODVER="$(sed -n 's/^version=//p' "$1/module.prop" 2>/dev/null | head -n 1 | tr -d ' \r')"
  IX_CURVER="$(dumpsys package "$IX_PKG" 2>/dev/null | grep -m1 'versionName=' | tr -d ' \r')"
  IX_CURVER="${IX_CURVER#*versionName=}"
  IX_MODBASE="${IX_MODVER%%-*}"
  if [ -n "$IX_CURVER" ] && { [ "$IX_CURVER" = "$IX_MODVER" ] || [ "$IX_CURVER" = "$IX_MODBASE" ]; }; then
    IX_EFFECTIVE=1
  else
    IX_EFFECTIVE=0
  fi
}

# 回写 module.prop 的 description（内容相同则不写；用 ENVIRON 传值避免 awk 转义）
ix_set_desc() {
  IX_SD_DIR="$1"
  IX_SD_DESC="$2"
  [ -f "$IX_SD_DIR/module.prop" ] || return 1
  IX_SD_CUR="$(sed -n 's/^description=//p' "$IX_SD_DIR/module.prop" 2>/dev/null | head -n 1)"
  [ "$IX_SD_CUR" = "$IX_SD_DESC" ] && return 0
  IX_SD_TMP="$IX_SD_DIR/.module.prop.tmp.$$"
  if IX_SD_DESC="$IX_SD_DESC" awk 'BEGIN{d=ENVIRON["IX_SD_DESC"]} /^description=/{print "description=" d; found=1; next} {print} END{if(!found) print "description=" d}' "$IX_SD_DIR/module.prop" > "$IX_SD_TMP" 2>/dev/null && [ -s "$IX_SD_TMP" ]; then
    # 原地覆盖，保留原文件的权限与 SELinux 上下文
    if cat "$IX_SD_TMP" > "$IX_SD_DIR/module.prop" 2>/dev/null; then
      rm -f "$IX_SD_TMP"
      return 0
    fi
  fi
  rm -f "$IX_SD_TMP"
  return 1
}

# 主用户 0 的桌面入口（LauncherAlias）当前是否可解析启用：启用返回 0
# 注意：😋已生效 只看版本号，不代表图标已启用或应用能启动，所以单独查询
ix_alias_enabled() {
  if cmd package query-activities --brief --user 0 -a android.intent.action.MAIN -c android.intent.category.LAUNCHER 2>/dev/null \
    | grep -q "${IX_PKG}/com\.rosan\.installer\.ui\.activity\.LauncherAlias"; then
    return 0
  fi
  # 兜底：部分设备 query-activities 输出格式不同，再用 resolve-activity 试一次
  cmd package resolve-activity --brief --user 0 -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$IX_PKG" 2>/dev/null \
    | tail -n 1 | grep -q 'LauncherAlias'
}

# 安装器进程是否存活（用于判断发起启动后是否启动即崩溃）
ix_proc_alive() {
  if command -v pidof >/dev/null 2>&1; then
    pidof "$IX_PKG" >/dev/null 2>&1
  else
    ps -A 2>/dev/null | grep -q "[ ]${IX_PKG}\$"
  fi
}

# 开机完成后（boot-completed 阶段，或 service.sh 等待 boot_completed 后）：
# 1) 有效（系统安装器版本 == 模块版本）时，幂等启用主用户图标（boot-completed.sh 常驻，不再自删）；
#    启用后校验 LauncherAlias 是否真的可解析，失败重试（个别设备 boot-completed 刚到时 pm 未就绪）
# 2) 回写模块描述：第一行只有状态（😋已生效 / 🧐未生效），后面接模块原描述
ix_post_boot() {
  IX_PB_DIR="$1"
  [ -f "$IX_PB_DIR/module.prop" ] || return 0
  ix_effective "$IX_PB_DIR"
  # 取原描述：先剥掉可能已写入的旧状态行，保证重复开机不会叠状态
  IX_PB_CUR="$(sed -n 's/^description=//p' "$IX_PB_DIR/module.prop" 2>/dev/null | head -n 1)"
  case "$IX_PB_CUR" in
    "😋已生效\\n"*) IX_PB_BASE="${IX_PB_CUR#😋已生效\\n}" ;;
    "🧐未生效\\n"*) IX_PB_BASE="${IX_PB_CUR#🧐未生效\\n}" ;;
    *) IX_PB_BASE="$IX_PB_CUR" ;;
  esac
  [ -n "$IX_PB_BASE" ] || IX_PB_BASE="替换HyperOS系统安装器，自适应元模块挂载。\\n安装器作者@wxxsfxyzm，模块基于ByteJuno二改，\\n模块实现思路参考@桜_y、@Deepline"
  mkdir -p "$IX_LOG_DIR" 2>/dev/null
  IX_PB_ALIAS=0
  if [ "$IX_EFFECTIVE" = "1" ]; then
    IX_PB_I=0
    while [ "$IX_PB_I" -lt 3 ]; do
      pm enable --user 0 "$IX_PKG/com.rosan.installer.ui.activity.LauncherAlias" >/dev/null 2>&1
      if ix_alias_enabled; then
        IX_PB_ALIAS=1
        break
      fi
      IX_PB_I=$((IX_PB_I + 1))
      [ "$IX_PB_I" -lt 3 ] && sleep 2
    done
    ix_set_desc "$IX_PB_DIR" "😋已生效\\n${IX_PB_BASE}"
  else
    ix_set_desc "$IX_PB_DIR" "🧐未生效\\n${IX_PB_BASE}"
  fi
  printf '%s\n' "$IX_EFFECTIVE" > "$IX_DATA_DIR/.last_effective" 2>/dev/null
  printf '[post-boot] %s effective=%s alias=%s installed=%s module=%s\n' "$(date '+%m-%d %H:%M')" "$IX_EFFECTIVE" "$IX_PB_ALIAS" "${IX_CURVER:-?}" "${IX_MODVER:-?}" > "$IX_LOG_DIR/launcher_alias.log" 2>/dev/null
  return 0
}

# 读取元模块 scan.ret（JSON 数组，pretty 格式）中本模块的挂载状态：
# 返回 0=已挂载 is_mounted=true；1=已扫描但未挂载；2=未找到/无文件
ix_scan_ret_state() {
  [ -f "$1" ] || return 2
  awk '
    /"id"[[:space:]]*:/ {
      if ($0 ~ /"InstallX_HyperOS"/) { hit=1; pend=1 } else { pend=0 }
    }
    pend && /"is_mounted"[[:space:]]*:[[:space:]]*true/ { mounted=1 }
    END {
      if (mounted) exit 0
      if (hit) exit 1
      exit 2
    }
  ' "$1"
}

# Action 失败时：按已启用的元模块给出对应检查点
ix_mm_diag() {
  case "${IX_ACTIVE_IDS:-}" in
    *nomount*)
      if [ -f /data/adb/nomount/disable ]; then
        ix_ui "  ! NoMount 处于禁用/安全模式"
        ix_ui "    见 /data/adb/nomount/disable"
      elif ix_nomount_failed; then
        ix_ui "  ! NoMount 上次启动失败已被自动禁用"
        ix_ui "    见其模块描述"
      fi
      IX_NM=/data/adb/modules/nomount/bin/nm
      if [ ! -x "$IX_NM" ]; then
        ix_ui "  ! 未找到 NoMount 的 nm（模块不完整？）"
      elif ! "$IX_NM" version >/dev/null 2>&1; then
        ix_ui "  ! NoMount 驱动未加载（nm version 失败）"
        ix_ui "    查内核补丁 / LKM"
      elif "$IX_NM" rule list 2>/dev/null | grep -q 'MIUIPackageInstaller\|InstallerX\.apk'; then
        ix_ui "  - NoMount 规则已存在（whiteout+注入）"
        ix_ui "    建议 NoMount v2.4.1+（whiteout 绕法兼容更早版本）"
      else
        ix_ui "  ! NoMount 已加载但无本模块规则："
        ix_ui "    看 skip_mount 与 nomount_fix 日志"
      fi
      ;;
    *magic_mount_rs*)
      if [ ! -f /data/adb/magic_mount/config.toml ]; then
        ix_ui "  ! 未找到 Magic Mount-rs 配置："
        ix_ui "    /data/adb/magic_mount/config.toml"
      else
        ix_scan_ret_state /data/adb/magic_mount/scan.ret
        case $? in
          0) ix_ui "  - Magic Mount-rs 已挂载本模块" ;;
          1)
            ix_ui "  ! Magic Mount-rs 已扫描但未挂载："
            ix_ui "    查 logcat -s MagicMount"
            ;;
          *)
            ix_ui "  ! Magic Mount-rs scan.ret 无本模块"
            ix_ui "    查 logcat -s MagicMount"
            ;;
        esac
      fi
      ;;
    *hybrid_mount*)
      if [ ! -f /data/adb/hybrid-mount/config.toml ]; then
        ix_ui "  ! 未找到 Hybrid Mount 配置："
        ix_ui "    /data/adb/hybrid-mount/config.toml"
      else
        ix_scan_ret_state /data/adb/hybrid-mount/scan.ret
        case $? in
          0) ix_ui "  - Hybrid Mount 已挂载本模块" ;;
          1)
            ix_ui "  ! Hybrid Mount 已扫描但未挂载："
            ix_ui "    查 logcat -s HybridMount"
            ;;
          *)
            ix_ui "  ! Hybrid Mount scan.ret 无本模块"
            ix_ui "    查 logcat -s HybridMount"
            ;;
        esac
      fi
      ;;
    *meta-overlayfs*)
      if [ -f /data/adb/metamodule/modules.img ] || [ -f /data/adb/modules/meta-overlayfs/modules.img ]; then
        if [ -d /data/adb/metamodule/mnt/InstallX_HyperOS ]; then
          ix_ui "  - meta-overlayfs 镜像中已有本模块"
        else
          ix_ui "  ! meta-overlayfs 镜像中未找到本模块目录"
        fi
      else
        ix_ui "  ! 未找到 meta-overlayfs 的 modules.img"
      fi
      ;;
    *)
      if [ "${IX_ACTIVE_N:-0}" -eq 0 ]; then
        if [ "${IX_NEED_MM:-0}" = "1" ]; then
          ix_ui "  ! 未启用元模块（NoMount / Magic Mount-rs）"
        else
          ix_ui "  - 使用管理器内置挂载，无需元模块"
        fi
      else
        ix_ui "  - 未识别的元模块（${IX_ACTIVE_IDS# }）："
        ix_ui "    请查看该元模块日志"
      fi
      ;;
  esac
}
