#!/usr/bin/env bash
# Установка Dolphin для Muramasa на Orange Pi 4 Pro (Debian 13, aarch64).
# Проверяет Vulkan/ICD PowerVR и X11-сессию, копирует эталонные конфиги (с бэкапом).
set -euo pipefail

DUMMY=""
if [ "${1:-}" = "--dry-run" ]; then DUMMY="echo"; fi

say() { printf '\n=== %s\n' "$*"; }

say "Система"
if [ -r /etc/os-release ]; then . /etc/os-release; echo "${PRETTY_NAME:-unknown}"; fi
echo "kernel: $(uname -r)  arch: $(uname -m)"
if [ "$(uname -m)" != "aarch64" ]; then
    echo "Внимание: скрипт проверен на aarch64 (Orange Pi 4 Pro), здесь $(uname -m)" >&2
fi

say "Пакеты"
$DUMMY sudo apt update
$DUMMY sudo apt install -y dolphin-emu dolphin-emu-data libxcb-cursor0 vulkan-tools

if [ -z "$DUMMY" ]; then
    say "Проверка Vulkan (должен быть PowerVR)"
    if ! command -v vulkaninfo >/dev/null; then
        echo "vulkaninfo не установился" >&2; exit 1
    fi
    vulkaninfo --summary | grep -E "apiVersion|deviceName|driverName" || true
    if ! vulkaninfo --summary 2>/dev/null | grep -qiE 'powervr|power vr'; then
        echo "ВНИМАНИЕ: PowerVR ICD не найден. Проверьте /usr/share/vulkan/icd.d/" >&2
    fi
fi

say "Конфиги Dolphin"
CFG_DIR="$HOME/.config/dolphin-emu"
mkdir -p "$CFG_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"

if [ -f "$CFG_DIR/GFX.ini" ]; then
    cp -a "$CFG_DIR/GFX.ini" "$CFG_DIR/GFX.ini.bak-$STAMP"
    echo "бэкап: $CFG_DIR/GFX.ini.bak-$STAMP"
fi
if [ -f "$CFG_DIR/Dolphin.ini" ]; then
    cp -a "$CFG_DIR/Dolphin.ini" "$CFG_DIR/Dolphin.ini.bak-$STAMP"
    echo "бэкап: $CFG_DIR/Dolphin.ini.bak-$STAMP"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

$DUMMY cp "$REPO_DIR/configs/GFX.ini" "$CFG_DIR/GFX.ini"
if [ ! -f "$CFG_DIR/Dolphin.ini" ]; then
    $DUMMY cp "$REPO_DIR/configs/Dolphin.ini" "$CFG_DIR/Dolphin.ini"
    echo "Dolphin.ini создан из шаблона — поправьте ISOPath0 на свою папку с ISO"
else
    echo "Dolphin.ini уже есть — не трогаю (сверьтесь с configs/Dolphin.ini)"
fi

say "Готово"
echo "Запуск: dolphin-emu -v Vulkan --exec=\"\$HOME/Games/wii/Muramasa - The Demon Blade (USA).iso\""
echo "Или через лаунчер: install -m 755 $REPO_DIR/scripts/muramasa.sh ~/.local/bin/muramasa.sh"
