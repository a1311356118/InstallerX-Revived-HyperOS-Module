# InstallerX NoMount 修复

## 解决什么

NoMount v2.4.0 在 `/product`（erofs）上对**同名 apk 替换**注入时，readdir 返回两条同名条目（同一虚拟 inode），`PackageManager` 报：

```
Failed to parse /product/priv-app/MIUIPackageInstaller: Split name null defined more than once
```

结果 `com.miui.packageinstaller` 被丢弃，系统无任何安装器 activity，模块“不生效”。

## 做法（纯 NoMount，无 mount）

1. `nm rule add --whiteout /product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk` 盖掉原包
2. `nm rule add /product/priv-app/MIUIPackageInstaller/InstallerX.apk /data/adb/modules/packageinstaller/product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk` 换名注入（新文件，NoMount readdir 正常）

`post-fs-data.sh` 执行一次，`post-mount.sh` 兜底一次（防止开机脚本时序早于 NoMount `module load --all`）。

## 安装

1. KernelSU 管理器 → 模块 → 安装 → 选 `packageinstaller_nomount_fix.zip`
2. 重启（用户手动）
3. 核验：

```sh
ls -lai /product/priv-app/MIUIPackageInstaller/     # 只应 1 条 InstallerX.apk
pm path com.miui.packageinstaller
cmd package resolve-activity -a android.intent.action.INSTALL_PACKAGE
cat /data/adb/InstallX_HyperOS/logs/packageinstaller_nomount_fix.log
```

## 前提与限制

- `/data/adb/modules/packageinstaller/` 原模块必须保留在，`product/priv-app/MIUIPackageInstaller/MIUIPackageInstaller.apk` 文件路径不能变（模块更新 zip 重装后仍然同路径，无需改本修复模块）。
- 日志看时序：如果 log 里 post-fs-data 那行目录已只有 InstallerX.apk，说明一次到位；若只有 post-mount 行正确也正常。
- 停用/卸载本修复模块后重启，会回到原故障态（NoMount 自动加载原模块又出双条目）。
- NoMount 上游修复发布新版本后，卸掉本修复模块重装 NoMount 即可。
