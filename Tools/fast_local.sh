#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG_FILE="$HOME/.mosto_local.env"
[[ -f "$CONFIG_FILE" ]] && source "$CONFIG_FILE"

detect_team() {
  if [[ -n "${APPLE_TEAM_ID:-}" ]]; then
    echo "$APPLE_TEAM_ID"
    return
  fi
  local tid
  tid=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*(\([A-Z0-9]\{10\}\)).*/\1/p' | head -n 1 || true)
  if [[ -z "$tid" ]]; then
    echo "错误：未自动检测到 Apple Team ID。" >&2
    echo "请先在终端执行一次：echo 'APPLE_TEAM_ID=你的10位TeamID' > ~/.mosto_local.env" >&2
    exit 1
  fi
  echo "$tid"
}

cmd_test() {
  echo "==> [1/2] 校验国标 8105 字表与 1-4 字洁净词库二进制门禁"
  /usr/bin/ruby Tools/verify_lexicon.rb
  echo "==> [2/2] 极速编译引擎并跑九宫格专项套件（约 5 秒）"
  swiftc -O Engine/*.swift EngineCLI/main.swift -o /tmp/mosto_cli
  /tmp/mosto_cli Keyboard/Resources/lexicon.bin t9suite
  echo "==> 九宫格专项全绿！如需直装真机请跑: zsh Tools/fast_local.sh phone"
}

cmd_gate() {
  cmd_test
  echo "==> [完整门禁] 跑双方案全量 gate（约 2–3 分钟）"
  /tmp/mosto_cli Keyboard/Resources/lexicon.bin gate | grep -E "scheme|PASS|FAIL|RECORD" || true
  SCHEME=quanpin /tmp/mosto_cli Keyboard/Resources/lexicon.bin gate | grep -E "scheme|PASS|FAIL|RECORD" || true
}

cmd_phone() {
  local team
  team="$(detect_team)"
  echo "==> Team ID: $team"
  echo "==> 查找已连接/局域网配对的 iPhone..."
  local udid
  local dev_json="/tmp/mosto_devicectl.json"
  rm -f "$dev_json"
  if xcrun devicectl list devices --json-output "$dev_json" >/dev/null 2>&1 && [[ -f "$dev_json" ]]; then
    udid=$(python3 - "$dev_json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for d in data.get("result", {}).get("devices", []):
    hw = d.get("hardwareProperties", {})
    conn = d.get("connectionProperties", {})
    if hw.get("reality") == "physical" and hw.get("platform") == "iOS":
        if conn.get("pairingState") == "paired":
            print(hw.get("udid") or d.get("identifier", ""))
            break
PY
)
  fi
  if [[ -z "${udid:-}" ]]; then
    udid=$(xcrun xctrace list devices 2>&1 | grep -E "iPhone.*\([0-9]+\.[0-9]+" | grep -v "Simulator" | head -n 1 | sed -E 's/.*\(([0-9A-Fa-f-]+)\)[[:space:]]*$/\1/' || true)
  fi
  if [[ -z "$udid" ]]; then
    echo "错误：未找到已连接的 iPhone。请先用数据线连一下手机并在手机上点信任，或确保与 Mac 在同一 Wi-Fi。" >&2
    exit 1
  fi
  echo "==> 目标真机 UDID: $udid"
  echo "==> 编译 Release 包并自动签名..."
  xcodebuild -project MossOttoKeyboard.xcodeproj -scheme MossOttoKeyboard \
    -configuration Release \
    -destination "id=$udid" \
    -derivedDataPath /tmp/mosto_dd \
    DEVELOPMENT_TEAM="$team" \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    build | grep -E "error:|\*\* " || true

  local app_path="/tmp/mosto_dd/Build/Products/Release-iphoneos/MossOttoKeyboard.app"
  if [[ ! -d "$app_path" ]]; then
    echo "错误：未找到编译产物 $app_path" >&2
    exit 1
  fi
  echo "==> 安装到 iPhone..."
  xcrun devicectl device install app --device "$udid" "$app_path"
  echo "==> 完成！在手机任意输入框切回系统键盘再切回 Mosto 键盘即可体验新版。"
}

cmd_tf() {
  local team build_num
  team="$(detect_team)"
  build_num="$(date +%y%m%d%H%M)"
  echo "==> Team ID: $team | 本地快传 Build 号: $build_num"

  rm -rf /tmp/mosto_tf && mkdir -p /tmp/mosto_tf
  echo "==> [1/2] 本地 Archive (Release)..."
  xcodebuild archive \
    -project MossOttoKeyboard.xcodeproj \
    -scheme MossOttoKeyboard \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath /tmp/mosto_tf/Mosto.xcarchive \
    DEVELOPMENT_TEAM="$team" \
    CURRENT_PROJECT_VERSION="$build_num" \
    -allowProvisioningUpdates | grep -E "error:|\*\* " || true

  if [[ ! -d /tmp/mosto_tf/Mosto.xcarchive ]]; then
    echo "错误：Archive 失败。" >&2
    exit 1
  fi

  cat > /tmp/mosto_tf/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>${team}</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST

  local auth_args=(-allowProvisioningUpdates)
  if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
    auth_args+=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  fi

  echo "==> [2/2] 直传 TestFlight..."
  xcodebuild -exportArchive \
    -archivePath /tmp/mosto_tf/Mosto.xcarchive \
    -exportOptionsPlist /tmp/mosto_tf/ExportOptions.plist \
    -exportPath /tmp/mosto_tf/export \
    "${auth_args[@]}" | grep -E "error:|Upload|\*\* " || true

  echo "==> 上传流程已结束（Build $build_num），Apple 处理完成后约 5–10 分钟会出现在 TestFlight。"
}

case "${1:-}" in
  test)  cmd_test ;;
  gate)  cmd_gate ;;
  phone) cmd_phone ;;
  tf)    cmd_tf ;;
  *)
    echo "用法:"
    echo "  zsh Tools/fast_local.sh test   # 5秒极速词库+九宫格专项测试"
    echo "  zsh Tools/fast_local.sh gate   # 完整双方案门禁（推 main 前跑一次）"
    echo "  zsh Tools/fast_local.sh phone  # 30秒直装到真机 iPhone（零等待 TestFlight）"
    echo "  zsh Tools/fast_local.sh tf     # 1-2分钟本机直传 TestFlight（绕过 GitHub）"
    exit 1
    ;;
esac
