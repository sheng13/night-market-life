#!/usr/bin/env bash
set -euo pipefail

package_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
data_dir="${XDG_DATA_HOME:-${HOME}/.local/share}"
if [[ "$(uname -m)" != x86_64 ]]; then
    printf '%s\n' '這個版本需要 Linux x86_64。' >&2
    exit 1
fi
case "$data_dir" in
    /*) ;;
    *) printf '%s\n' 'XDG_DATA_HOME 必須是絕對路徑。' >&2; exit 1 ;;
esac
case "$data_dir" in
    *$'\n'*|*$'\r'*|*'"'*|*'$'*|*'%'*|*'\'*|*'`'*)
        printf '%s\n' 'XDG_DATA_HOME 含啟動檔無法安全引用的字元。' >&2
        exit 1 ;;
esac
app_dir="$data_dir/night-market-life"
desktop_path="$data_dir/applications/night-market-life.desktop"
for name in '夜市人生.x86_64' night-market-icon-v2.svg night-market-life.desktop LICENSE-GODOT.txt COPYRIGHT-GODOT.txt; do
    if [[ ! -f "$package_dir/$name" ]]; then
        printf '缺少安裝檔案：%s\n' "$name" >&2
        exit 1
    fi
done

install -d -- "$app_dir" "$data_dir/applications"
install -m 755 -- "$package_dir/夜市人生.x86_64" "$app_dir/night-market-life"
install -m 644 -- "$package_dir/night-market-icon-v2.svg" "$app_dir/"
install -m 644 -- "$package_dir/LICENSE-GODOT.txt" "$package_dir/COPYRIGHT-GODOT.txt" "$app_dir/"
while IFS= read -r line; do
    case "$line" in
        Exec=*) printf 'Exec="%s"\n' "$app_dir/night-market-life" ;;
        Icon=*) printf 'Icon=%s\n' "$app_dir/night-market-icon-v2.svg" ;;
        *) printf '%s\n' "$line" ;;
    esac
done < "$package_dir/night-market-life.desktop" > "$desktop_path"

printf '已安裝到應用程式選單：%s\n' "$desktop_path"
