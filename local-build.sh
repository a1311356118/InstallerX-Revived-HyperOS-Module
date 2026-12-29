#!/usr/bin/env bash
# 本地编译小米版 InstallerX Revived 模块（在 PC 上跑，不是手机）
# 依赖：bash、git、perl、zip/unzip、JDK 25、Android SDK（ANDROID_HOME）、网络拉 Gradle 依赖
# 用法：
#   export ANDROID_HOME=/path/to/android-sdk
#   export SIGNING_KEY_STORE_BASE64=$(base64 -w0 module.jks)
#   export SIGNING_STORE_PASSWORD=***
#   export SIGNING_KEY_ALIAS=installerx
#   export SIGNING_KEY_PASSWORD=***
#   TAG=26.12.02dca3c ./local-build.sh
#   TAG=26.12.02dca3c SUFFIX=FixMount ./local-build.sh   # 手动重建带后缀，产物 ...-26.12.02dca3c-FixMount.zip
set -euo pipefail

UPSTREAM=${UPSTREAM_REPO:-https://github.com/wxxsfxyzm/InstallerX-Revived.git}
TAG=${TAG:-26.12.02dca3c}
APP_ID=com.miui.packageinstaller
OFFSET=1000000000
HERE=$(cd "$(dirname "$0")" && pwd)
# 模块侧修订（与 CI 一致）：versionCode = OFFSET + 上游提交数*100 + rev（rev 取 0-99）
# 版本名 = <TAG>（默认），本地要额外标记时用 SUFFIX=FixMount ./local-build.sh → <TAG>-FixMount
REV=$(sed -n 's/^rev=//p' "$HERE/module-revision" 2>/dev/null | head -n 1 | tr -d ' \r')
REV=${REV:-0}
SUFFIX=${SUFFIX:-}
VER="$TAG${SUFFIX:+-$SUFFIX}"
DIST="$HERE/dist"
mkdir -p "$DIST"

for v in ANDROID_HOME SIGNING_KEY_STORE_BASE64 SIGNING_STORE_PASSWORD SIGNING_KEY_ALIAS SIGNING_KEY_PASSWORD; do
  [ -n "${!v:-}" ] || { echo "缺少环境变量 $v"; exit 1; }
done

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"
GITHUB_OK=$(curl -s -m 6 -o /dev/null -w "%{http_code}" https://github.com/ || true)
REPO_SLUG="${UPSTREAM#https://github.com/}"
REPO_SLUG="${REPO_SLUG%.git}"
# macOS 下 github.com 不通时，先复用本地缓存的 upstream-src/<TAG>（git clone 产物，带 .git）
CACHE_SRC="${UPSTREAM_CACHE:-$HERE/upstream-src/$TAG}"
if [ -d "$CACHE_SRC/.git" ]; then
  echo "使用本地缓存的 upstream 源码（含 .git）: $CACHE_SRC"
  git clone --quiet --branch "$TAG" "$CACHE_SRC" upstream 2>/dev/null || cp -R "$CACHE_SRC" upstream
  COMMITS=$(git -C upstream rev-list --count HEAD)
elif [ "$GITHUB_OK" = "200" ] && git clone --branch "$TAG" "$UPSTREAM" upstream 2>/dev/null; then
  COMMITS=$(git -C upstream rev-list --count HEAD)
else
  echo "github.com direct unavailable, fallback to codeload tarball (no .git; versionCode uses fallback)"
  rm -rf upstream upstream.tar.gz
  curl -fL --retry 3 -o upstream.tar.gz "https://codeload.github.com/$REPO_SLUG/tar.gz/refs/tags/$TAG"
  mkdir -p upstream && tar -xzf upstream.tar.gz -C upstream --strip-components=1
  COMMITS="${UPSTREAM_COMMITS:-1677}"
fi
CODE=$((OFFSET + COMMITS * 100 + REV))
echo "上游 $TAG, 提交数 $COMMITS, 模块修订 $REV, 版本 $VER, versionCode=$CODE"
if [ "$REV" -gt 99 ] 2>/dev/null; then echo "module-revision rev 必须 0-99（否则会撞上上游下一提交的 versionCode 段）"; exit 1; fi

# 1) LauncherAlias 默认禁用（工作台/分身不显示图标；user 0 由 boot-completed.sh 开机完成后 pm enable --user 0）
cd upstream
perl -0pi -e 's/(<activity-alias\s+android:name="com\.rosan\.installer\.ui\.activity\.LauncherAlias".*?android:enabled=")true(")/${1}false${2}/s' app/src/main/AndroidManifest.xml
grep -q 'LauncherAlias' app/src/main/AndroidManifest.xml || { echo "LauncherAlias 不见了，退出"; exit 1; }
grep -A4 'LauncherAlias' app/src/main/AndroidManifest.xml | grep -q 'android:enabled="false"' || { echo "LauncherAlias 未改成 enabled=false"; exit 1; }

# 2) versionCode 加偏移（高于原厂 com.miui.packageinstaller 的 55700）
#    直接写死为 $CODE，不依赖 getGitCommitCount()（tarball 无 .git 时会回退成常量 520）
F=app/build.gradle.kts
grep -q 'versionCode = project.getGitCommitCount()' "$F" || { echo "$F 里找不到 versionCode 行"; exit 1; }
perl -pi -e "s/versionCode = project\.getGitCommitCount\(\)/versionCode = ${CODE}/" "$F"

# 3) 签名
mkdir -p keystore
printf "%s" "$SIGNING_KEY_STORE_BASE64" | openssl base64 -d -A > keystore/module.jks
{
  echo "storeFile=keystore/module.jks"
  echo "keyAlias=$SIGNING_KEY_ALIAS"
  echo "keyPassword=$SIGNING_KEY_PASSWORD"
  echo "storePassword=$SIGNING_STORE_PASSWORD"
} > keystore.properties

# 4) 编译（tag 纯数字用 Stable，带 hash 的用 Preview，与 CI 一致）
if echo "$TAG" | grep -qE '^[0-9]+\.[0-9]+(\.[0-9]+)?$'; then FLAVOR=Stable; else FLAVOR=Preview; fi
chmod +x ./gradlew
./gradlew "assemble${FLAVOR}Release" -PAPP_ID="$APP_ID"

APK=$(find app/build/outputs/apk -path '*/release/*.apk' | head -n 1)
[ -n "$APK" ] || { echo "找不到构建产物"; exit 1; }

# 5) 校验包名/versionCode/签名
BT=$(ls -1d "$ANDROID_HOME"/build-tools/* | sort | tail -n 1)
BADGING=$("$BT/aapt2" dump badging "$APK" | head -n 1)
echo "$BADGING"
echo "$BADGING" | grep -q "name='$APP_ID'" || { echo "包名不对"; exit 1; }
echo "$BADGING" | grep -q "versionCode='$CODE'" || { echo "versionCode 不对"; exit 1; }
"$BT/apksigner" verify --print-certs "$APK" | tee certs.txt
grep -q 'Android Debug' certs.txt && { echo "APK 是 debug 签名"; exit 1; }

# 6) 打模块 zip
OUT="$WORK/out"
mkdir -p "$OUT"
cp -a "$HERE/module" "$OUT/module"
DIR="$OUT/module/system/product/priv-app/MIUIPackageInstaller"
mkdir -p "$DIR"
cp "$APK" "$DIR/MIUIPackageInstaller.apk"
cat > "$OUT/module/module.prop" <<EOF
id=InstallX_HyperOS
name=InstallX Revived For HyperOS
version=$VER
versionCode=$CODE
author=Nerder
description=替换HyperOS系统安装器，自适应元模块挂载。\n安装器作者@wxxsfxyzm，模块基于ByteJuno二改，\n模块实现思路参考@桜_y、@Deepline
updateJson=https://raw.githubusercontent.com/${LOCAL_REPO:-nerder-real/InstallerX-Revived-HyperOS-Module}/main/update.json
EOF
ZIP="$DIST/InstallerX-Revived-HyperOS-$VER.zip"
rm -f "$ZIP"
( cd "$OUT/module" && zip -r9 "$ZIP" . >/dev/null )
echo "完成：$ZIP"
unzip -l "$ZIP" | tail -12
