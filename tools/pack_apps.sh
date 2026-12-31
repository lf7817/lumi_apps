#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHON="${PYTHON:-python3}"
PACKER="$ROOT/tools/pack_dap.py"
OUTPUT="$ROOT/dist"
SELECTED=()

usage() {
    cat <<'EOF'
用法：
  tools/pack_apps.sh [应用...] [-o 输出目录]

不带应用参数时打包 apps/ 下的全部应用。

示例：
  tools/pack_apps.sh
  tools/pack_apps.sh parking
  tools/pack_apps.sh parking weather
  tools/pack_apps.sh parking -o build/dap
  tools/pack_apps.sh --output build/dap

应用参数可以是 apps/ 下的目录名，也可以是包含 manifest.json 的目录路径。
默认输出目录为仓库根目录下的 dist/。
EOF
}

while (($# > 0)); do
    case "$1" in
        -o|--output)
            if (($# < 2)); then
                echo "错误：$1 需要一个输出目录" >&2
                exit 2
            fi
            OUTPUT="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            SELECTED+=("$@")
            break
            ;;
        -*)
            echo "错误：未知参数 $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            SELECTED+=("$1")
            shift
            ;;
    esac
done

TARGETS=()
if ((${#SELECTED[@]} == 0)); then
    shopt -s nullglob
    for app_dir in "$ROOT"/apps/*; do
        if [[ -f "$app_dir/manifest.json" ]]; then
            TARGETS+=("$app_dir")
        fi
    done
    shopt -u nullglob
else
    for app in "${SELECTED[@]}"; do
        if [[ -d "$ROOT/apps/$app" && -f "$ROOT/apps/$app/manifest.json" ]]; then
            TARGETS+=("$ROOT/apps/$app")
        elif [[ -d "$app" && -f "$app/manifest.json" ]]; then
            TARGETS+=("$app")
        else
            echo "错误：找不到应用 $app" >&2
            exit 1
        fi
    done
fi

if ((${#TARGETS[@]} == 0)); then
    echo "错误：没有找到可打包的应用" >&2
    exit 1
fi

mkdir -p "$OUTPUT"

for app_dir in "${TARGETS[@]}"; do
    "$PYTHON" "$PACKER" "$app_dir" -o "$OUTPUT"
done
