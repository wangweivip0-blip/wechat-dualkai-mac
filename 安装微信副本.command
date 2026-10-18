#!/bin/bash
set -euo pipefail
pause() { printf '\n按回车关闭窗口…'; read -r _ || true; }
fail() { printf '\n%s\n' "$1"; pause; exit 1; }
trap 'printf "\n安装未完成，请查看上方错误。\n"; pause' ERR
printf '微信副本安装助手\n\n'
source_app=''
for app in /Applications/WeChat.app /Applications/微信.app "$HOME/Applications/WeChat.app" "$HOME/Applications/微信.app"; do
  [ -d "$app" ] || continue
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null || true)
  if [ "$id" = com.tencent.xinWeChat ]; then source_app="$app"; break; fi
done
if [ -z "$source_app" ]; then
  source_app=$(/usr/bin/osascript -e 'POSIX path of (choose application with prompt "请选择原版微信" as alias)')
  source_app=${source_app%/}
fi
plist="$source_app/Contents/Info.plist"
id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist" 2>/dev/null || true)
[ "$id" = com.tencent.xinWeChat ] || fail '请选择原版微信，不能选择已修改标识的副本。'
file_name=${source_app##*/}
file_name=${file_name%.app}
display_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$plist" 2>/dev/null || true)
if [ -z "$display_name" ]; then
  display_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$plist" 2>/dev/null || true)
fi
display_name=${display_name:-$file_name}
printf '已识别到原版微信\n应用文件名称：%s\n应用内部名称：%s\n安装路径：%s\n\n' "$file_name" "$display_name" "$source_app"
printf '副本编号（默认 4）：'
IFS= read -r number
number=${number:-4}
[[ "$number" =~ ^[1-9][0-9]{0,8}$ ]] || fail '编号必须为 1 至 9 位正整数。'
printf '副本名称（默认 微信%s，支持中英文和空格）：' "$number"
IFS= read -r name
name=${name:-微信$number}
name=${name%.app}
case "$name" in ''|.|..|*/*|*:*) fail '名称不能为空或包含 /、:。';; esac
target="/Applications/$name.app"
[ ! -e "$target" ] && [ ! -L "$target" ] || fail '该名称已存在，请更换名称。'
bundle_id="com.tencent.xinWeChat.dup$number"
for app in /Applications/*.app "$HOME"/Applications/*.app; do
  [ -d "$app" ] || continue
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null || true)
  [ "$id" != "$bundle_id" ] || fail "编号已被使用：$app"
done
printf '\n原版名称：%s\n副本名称：%s\n安装位置：%s\n将清除副本扩展属性并重新签名，可能影响登录及权限。\n继续安装？输入 y：' "$file_name" "$name" "$target"
IFS= read -r answer
case "$answer" in y|Y) ;; *) printf '已取消。\n'; pause; exit 0;; esac
printf '\n请输入管理员密码（输入时不显示字符）。\n'
sudo /bin/bash -s -- "$source_app" "$target" "$bundle_id" "$name" <<'ROOT'
set -euo pipefail
src=$1; dst=$2; bid=$3; name=$4
[ -d "$src" ]
[ ! -e "$dst" ] && [ ! -L "$dst" ]
stage=$(/usr/bin/mktemp -d /Applications/.wechat-copy.XXXXXXXX)
trap '/bin/rm -rf -- "$stage"' EXIT
app="$stage/copy.app"
/usr/bin/ditto "$src" "$app"
plist="$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $bid" "$plist"
/usr/bin/plutil -replace CFBundleName -string "$name" "$plist"
/usr/bin/plutil -replace CFBundleDisplayName -string "$name" "$plist"
while IFS= read -r -d '' localized; do
  /usr/bin/plutil -remove CFBundleName "$localized" 2>/dev/null || true
  /usr/bin/plutil -remove CFBundleDisplayName "$localized" 2>/dev/null || true
done < <(/usr/bin/find "$app/Contents/Resources" -name InfoPlist.strings -type f -print0)
/usr/bin/xattr -cr "$app"
/usr/bin/codesign --force --deep --sign - "$app"
/usr/bin/codesign --verify --deep --strict "$app"
[ ! -e "$dst" ] && [ ! -L "$dst" ]
/bin/mv -n "$app" "$dst"
[ ! -d "$app" ]
ROOT
printf '\n安装完成：%s\n' "$target"
/usr/bin/open -R "$target" || true
pause
