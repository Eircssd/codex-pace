#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
mkdir -p "$HOME/Applications"
dest="$HOME/Applications/Codex Pace.app"
if [[ -e "$dest" ]]; then
  id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$dest/Contents/Info.plist" 2>/dev/null || true)
  if [[ "$id" != com.eircssd.codexpace ]]; then echo "目标存在不同应用，已停止以免覆盖：$dest" >&2; exit 1; fi
  # Stop only the exact existing app executable, not other Codex processes.
  while IFS= read -r pid; do [[ -n "$pid" ]] && kill -TERM "$pid" || true; done < <(ps -axo pid=,command= | awk -v p="$dest/Contents/MacOS/CodexPace" '{id=$1;sub(/^[ ]*[0-9]+[ ]+/,""); if($0==p||index($0,p" ")==1) print id}')
  backup="$HOME/Applications/.Codex Pace.backup.$(date +%Y%m%d%H%M%S)"
  mv "$dest" "$backup"
  if ! ditto "build/Codex Pace.app" "$dest"; then rm -rf "$dest"; mv "$backup" "$dest"; exit 1; fi
  rm -rf "$backup"
else
  ditto "build/Codex Pace.app" "$dest"
fi
/usr/bin/codesign --verify --deep --strict "$dest"
open "$dest"
echo "Installed: $dest"
