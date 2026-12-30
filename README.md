# InstallX Revived For HyperOS

将 InstallerX Revived 通过模块形式替换为小米 HyperOS 系统安装器，避免 123 云盘等应用调用官方默认安装器。模块核心逻辑为替换 `com.miui.packageinstaller`，并修复 NoMount 下同名替换的 readdir 双条目问题。

模块采用标准 `system/product/priv-app/MIUIPackageInstaller/` 布局，由挂载后端原生覆盖 `/product`：KernelSU v3.0+ / APatch 需先安装并启用一个元模块（Magic Mount-rs、meta-overlayfs、Hybrid Mount、NoMount 等任选其一）；Magisk 可直接挂载。使用 NoMount 时由模块脚本通过 `nm` whiteout 原厂 apk 并改名为 `InstallerX.apk` 注入（NoMount ≤ v2.4.0 同名替换会 readdir 双条目，故用此绕法）。

## 安装

> 前提：KernelSU v3.0+ / APatch 已移除内置挂载，请先安装并启用任一挂载元模块（meta-overlayfs / Magic Mount-rs / Hybrid Mount / NoMount 任选其一，且同时只能启用一个）；Magisk 用户可跳过此步。

1. 卸载其他安装器模块后，刷入模块 zip 并重启。
2. 已安装本模块的设备支持在 KernelSU 等管理器中通过 `update.json` 在线检测并更新。

核验（重启后 / 在模块管理器点 Action 无反应时）：

```sh
ls -lai /product/priv-app/MIUIPackageInstaller/   # 仅 InstallerX.apk（NoMount）或同名 MIUIPackageInstaller.apk（其它挂载后端）
pm path com.miui.packageinstaller                # 路径应为 /product/priv-app/MIUIPackageInstaller/ 下
dumpsys package com.miui.packageinstaller | grep -iE 'versionName|LauncherAlias'   # versionName 应为本模块版本而非原厂 5.x
```

> Magic Mount-rs、meta-overlayfs、Hybrid Mount 用户无需额外配置（标准布局自动生效）；NoMount 用户建议使用 v2.4.1+（本模块的 whiteout 脚本兼容 ≤ v2.4.0）。若仍不生效，请确认对应元模块自身已启用（如 mmrs 查看 `/data/adb/magic_mount/config.toml` 与 `logcat -s MagicMount`），并且没有在管理器里禁用本模块。

## 构建

- **GitHub Actions**：
  - 自动：每周一检查上游新版本，有更新时自动构建发布，版本名与 zip 名均为上游 tag（如 `26.12.02dca3c`）。
  - 手动（`workflow_dispatch`）：上游未更新、但模块脚本有改动时，把 `module-revision` 的 `rev` +1 提交，再手动触发并填写 `suffix`（如 `FixMount`），产物为 `InstallerX-Revived-HyperOS-<TAG>-<suffix>.zip`；`ref` 可指定上游 tag，`force` 可重建同名 Release。
  - 版本号规则：`versionCode = 1000000000 + 上游提交数 × 100 + rev`（`rev` 取 0–99），上游每提交占 100 段；KSU 在线更新只比较 `versionCode`，所以改模块后必须递增 `rev`。
- **本地**：执行 `./build_run.sh`，产物为 `dist/InstallerX-Revived-HyperOS-<TAG>.zip`；需要带后缀时用 `SUFFIX=FixMount ./local-build.sh`（需 JDK 25、Android SDK 及 bash/perl/zip，脚本读取 `JAVA_HOME`、`ANDROID_HOME` 与 `SIGNING_*` 环境变量）。

> 模块运行日志在 `/data/adb/InstallX_HyperOS/logs/`（`install.log` 最近一次刷入自检、`launcher_alias.log` 最近一次开机状态、`packageinstaller_nomount_fix.log` NoMount 规则记录）；卸载模块时整目录清理。

Actions secrets：

| Secret | 说明 |
|---|---|
| `SIGNING_KEY_STORE_BASE64` | 签名密钥库 `module.jks` 的 Base64 内容 |
| `SIGNING_STORE_PASSWORD` | 密钥库密码 |
| `SIGNING_KEY_ALIAS` | 密钥别名（`installerx`） |
| `SIGNING_KEY_PASSWORD` | 密钥密码（与密钥库密码相同） |

> 上游 InstallerX-Revived 依赖的 miuix UI 组件库以 `SNAPSHOT` 形式发布在 GitHub Packages，会被上游后续发布覆盖。CI 构建时会按 `libs.versions.toml` 里的提交 hash 自动拉取 `compose-miuix-ui/miuix` 源码、编译并发布到本地 Maven（带缓存），无需额外 secret 或依赖缓存 Release。

## 已知限制

- 签名密钥 `module.jks` 丢失后无法恢复，届时需重新生成并同步更新 CI secrets。

## 感谢名单

- **项目核心**：[wxxsfxyzm/InstallerX-Revived](https://github.com/wxxsfxyzm/InstallerX-Revived) —— 安装器本体
- **原模块作者**：[ByteJuno/InstallerX-Revived-AOSP-Module](https://github.com/ByteJuno/InstallerX-Revived-AOSP-Module) —— 本项目基于该仓库二改
- **安装器模块、NoMount 挂载思路参考**：酷安 [@桜_y](https://www.coolapk.com/u/26454011)、[@Deepline](https://www.coolapk.com/u/22552086)

## 开源协议

[GPL-3.0](LICENSE)
