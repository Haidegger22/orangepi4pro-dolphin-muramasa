#!/usr/bin/env bash
# Установка Dolphin для Muramasa на Orange Pi 4 Pro (Debian 13, aarch64).
#
# Что делает:
#   1) ставит пакеты (dolphin-emu, libxcb-cursor0, vulkan-tools);
#   2) проверяет, что Vulkan — это PowerVR BXM-4-64;
#   3) раскладывает эталонные конфиги с бэкапом существующих;
#   4) по флагу --with-launcher ставит лаунчер в ~/.local/bin/muramasa.sh.
#
# Флаги:
#   --dry-run        показать все шаги, ничего не менять и не запускать apt
#   --with-launcher  установить лаунчер muramasa.sh
set -euo pipefail

DRY=0
WITH_LAUNCHER=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY=1 ;;
        --with-launcher) WITH_LAUNCHER=1 ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "неизвестный флаг: $arg" >&2; exit 2 ;;
    esac
done

run() {
    if [ "$DRY" = 1 ]; then printf '  [dry-run] %s\n' "$*"; else "$@"; fi
}

say() { printf '\n=== %s\n' "$*"; }

say "Система"
if [ -r /etc/os-release ]; then . /etc/os-release; echo "${PRETTY_NAME:-unknown}"; fi
echo "kernel: $(uname -r)  arch: $(uname -m)"
if [ "$(uname -m)" != "aarch64" ]; then
    echo "Внимание: скрипт проверен на aarch64 (Orange Pi 4 Pro), здесь $(uname -m)" >&2
fi

say "Графическая сессия"
echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-<пусто>}  DISPLAY=${DISPLAY:-<пусто>}"
if [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
    echo "Внимание: README проверен на X11. На Wayland Dolphin может не стартовать." >&2
fi
if [ -z "${DISPLAY:-}" ]; then
    echo "Внимание: DISPLAY не задан. Для запуска игры понадобится DISPLAY=:0 и XAUTHORITY." >&2
fi

if pgrep -x dolphin-emu >/dev/null; then
    echo "Dolphin сейчас запущен: он пишет конфиги при выходе и перезапишет установленные." >&2
    echo "Закройте Dolphin штатно (без kill -9) и запустите скрипт снова." >&2
    exit 1
fi

say "Пакеты"
run sudo apt update
run sudo apt install -y dolphin-emu dolphin-emu-data libxcb-cursor0 vulkan-tools

say "Проверка Vulkan (должен быть PowerVR)"
if [ "$DRY" = 1 ]; then
    echo "  [dry-run] vulkaninfo --summary | grep -E 'apiVersion|deviceName|driverName'"
else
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
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
STAMP="$(date +%Y%m%d-%H%M%S)"

run mkdir -p "$CFG_DIR"

if [ -f "$CFG_DIR/GFX.ini" ]; then
    run cp -a "$CFG_DIR/GFX.ini" "$CFG_DIR/GFX.ini.bak-$STAMP"
    echo "бэкап: $CFG_DIR/GFX.ini.bak-$STAMP"
fi
if [ -f "$CFG_DIR/Dolphin.ini" ]; then
    run cp -a "$CFG_DIR/Dolphin.ini" "$CFG_DIR/Dolphin.ini.bak-$STAMP"
    echo "бэкап: $CFG_DIR/Dolphin.ini.bak-$STAMP"
fi

run cp "$REPO_DIR/configs/GFX.ini" "$CFG_DIR/GFX.ini"

if [ -f "$CFG_DIR/Dolphin.ini" ]; then
    echo "Dolphin.ini уже есть — не трогаю. Сверьтесь с $REPO_DIR/configs/Dolphin.ini:"
    echo "  SkipIdle=True, OverclockEnable=True, Overclock=0.6, CPUCore=4, DSPHLE=True, DSPThread=True, AudioLatency=15"
else
    run cp "$REPO_DIR/configs/Dolphin.ini" "$CFG_DIR/Dolphin.ini"
    echo "Dolphin.ini создан из шаблона — поправьте ISOPath0 на свою папку с ISO"
fi

if [ "$WITH_LAUNCHER" = 1 ]; then
    say "Лаунчер"
    run install -m 755 "$REPO_DIR/scripts/muramasa.sh" "$HOME/.local/bin/muramasa.sh"
    echo "установлен: $HOME/.local/bin/muramasa.sh"
fi

say "Готово"
echo "Запуск: dolphin-emu -v Vulkan --exec=\"\$HOME/Games/wii/Muramasa - The Demon Blade (USA).iso\""
if [ "$WITH_LAUNCHER" = 0 ]; then
    echo "Лаунчер (защита от двойного запуска, лимит памяти): install -m 755 $REPO_DIR/scripts/muramasa.sh ~/.local/bin/muramasa.sh"
fi
