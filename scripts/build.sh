#!/usr/bin/env bash
# 叶读 LeafRead 一键构建 / 打包 ipa（在 macOS 上运行）
#
# 用法：
#   ./scripts/build.sh --team ABCDE12345 --bundle com.yourname.leafread
#   ./scripts/build.sh --team ABCDE12345 --bundle com.yourname.leafread --method ad-hoc
#   ./scripts/build.sh --unsigned
#
# 说明：
#   - 默认签名模式使用 Xcode 自动签名（需已在本机 Xcode 登录 Apple ID），产出可直接安装的 ipa。
#   - --unsigned 产出未签名 ipa，供 Sideloadly / AltStore / Feather 用你的 Apple ID 自签安装。
#   - --method 可选 development（默认，真机调试）、ad-hoc（需付费开发者账号并登记设备 UDID）、
#     app-store-connect（上传 App Store / TestFlight）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SCHEME="LeafRead"
APP_NAME="LeafRead"
BUILD_DIR="$ROOT/build"
ARCHIVE="$BUILD_DIR/LeafRead.xcarchive"
EXPORT_DIR="$BUILD_DIR/ipa"
EXPORT_PLIST="$BUILD_DIR/ExportOptions.plist"

TEAM_ID="${TEAM_ID:-}"
BUNDLE_ID="${BUNDLE_ID:-com.example.leafread}"
METHOD="${METHOD:-development}"
MODE="signed"

usage() {
  cat <<'EOF'
叶读 LeafRead 打包脚本

用法：
  ./scripts/build.sh --team <TEAM_ID> [--bundle <BUNDLE_ID>] [--method development|ad-hoc|app-store-connect]
  ./scripts/build.sh --unsigned

参数：
  --team     Apple 开发者 Team ID（Xcode → Settings → Accounts 中可查看，10 位字符）
  --bundle   Bundle Identifier，默认 com.example.leafread；免费账号请改成独一无二的值，如 com.yourname.leafread
  --method   导出方式，默认 development
  --unsigned 不签名，产出 build/LeafRead-unsigned.ipa
  -h, --help 显示本帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --team) TEAM_ID="${2:-}"; shift 2 ;;
    --bundle) BUNDLE_ID="${2:-}"; shift 2 ;;
    --method) METHOD="${2:-}"; shift 2 ;;
    --unsigned) MODE="unsigned"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数：$1" >&2; usage; exit 1 ;;
  esac
done

# 1) 环境检查
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "未找到 xcodebuild：请确认在 macOS 上并已安装 Xcode。" >&2
  exit 1
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "未找到 xcodegen：请先执行 brew install xcodegen。" >&2
  exit 1
fi
if [[ "$MODE" == "signed" && -z "$TEAM_ID" ]]; then
  echo "缺少 --team <TEAM_ID>（或设置环境变量 TEAM_ID）。只想产出未签名 ipa 请用 --unsigned。" >&2
  exit 1
fi

echo "==> Xcode 版本"
xcodebuild -version

# 2) 生成 Xcode 工程
echo "==> 生成 LeafRead.xcodeproj"
xcodegen generate

rm -rf "$ARCHIVE" "$EXPORT_DIR"
mkdir -p "$BUILD_DIR"

# 3) 归档
if [[ "$MODE" == "unsigned" ]]; then
  echo "==> 归档（不签名）"
  xcodebuild -project LeafRead.xcodeproj -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    CODE_SIGN_ENTITLEMENTS="" \
    archive

  APP_PATH="$ARCHIVE/Products/Applications/$APP_NAME.app"
  if [[ ! -d "$APP_PATH" ]]; then
    echo "归档产物缺失：$APP_PATH" >&2
    exit 1
  fi

  echo "==> 打包未签名 ipa"
  rm -rf "$EXPORT_DIR"
  mkdir -p "$EXPORT_DIR/Payload"
  cp -R "$APP_PATH" "$EXPORT_DIR/Payload/"
  (cd "$EXPORT_DIR" && zip -qry "$BUILD_DIR/$APP_NAME-unsigned.ipa" Payload)
  rm -rf "$EXPORT_DIR"
  echo
  echo "完成：$BUILD_DIR/$APP_NAME-unsigned.ipa"
  echo "下一步：用 Sideloadly / AltStore / Feather 选择该 ipa，输入你的 Apple ID 完成自签安装。"
  exit 0
fi

echo "==> 归档（自动签名，Team=$TEAM_ID，Bundle=$BUNDLE_ID）"
xcodebuild -project LeafRead.xcodeproj -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$TEAM_ID" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates \
  archive

# 4) 生成导出配置并导出 ipa
cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>$METHOD</string>
    <key>teamID</key>
    <string>$TEAM_ID</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>compileBitcode</key>
    <false/>
    <key>destination</key>
    <string>export</string>
</dict>
</plist>
PLIST

echo "==> 导出 ipa（method=$METHOD）"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_PLIST" -allowProvisioningUpdates

IPA_PATH="$(find "$EXPORT_DIR" -maxdepth 1 -name '*.ipa' | head -n 1)"
if [[ -z "$IPA_PATH" ]]; then
  echo "未找到导出的 ipa，请检查上方 xcodebuild 输出。" >&2
  exit 1
fi

echo
echo "完成：$IPA_PATH"
echo "安装：连接 iPhone 后用 Xcode → Window → Devices and Simulators 拖入，或直接用 Apple Configurator / Sideloadly 安装。"
