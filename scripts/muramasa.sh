#!/usr/bin/env bash
# Muramasa: The Demon Blade (Wii) в Dolphin.
# Vulkan обязателен: OpenGL/Zink на PowerVR даёт чёрный экран.
#
# Защита от зависания системы (выведена из разбора падений 08.12.2026):
#  1) жёстко один экземпляр (flock) — две игры одновременно заваливали GPU;
#  2) Dolphin закрывается только штатно (SIGTERM), без kill -9:
#     убитый посреди кадра эмулятор оставляет GPU-контекст в драйвере PowerVR,
#     и следующий запуск вешает плату;
#  3) если GPU уже зависал в этой загрузке — игра не стартует, нужна перезагрузка;
#  4) лимит памяти на игру: при утечке умирает Dolphin, а не рабочий стол.
# Обход: MURAMASA_NO_LIMIT=1, MURAMASA_NO_KILL=1, MURAMASA_IGNORE_GPU_HANG=1.
set -u

export DISPLAY="${DISPLAY:-:0}"
export XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}"

ISO="${MURAMASA_ISO:-$HOME/Games/wii/Muramasa - The Demon Blade (USA).iso}"
LOG="/tmp/dolphin-muramasa.log"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/muramasa.lock"
MEM_MAX="${MURAMASA_MEM_MAX:-5G}"

notify() {
    echo "$*" >&2
    (command -v notify-send >/dev/null && notify-send "Muramasa" "$*") 2>/dev/null
}

[ -f "$ISO" ] || { echo "нет образа: $ISO" >&2; exit 1; }

# --- один экземпляр ---
exec 9>"$LOCK"
if ! flock -n 9; then
    notify "Игра уже запущена — второй экземпляр не стартует."
    exit 0
fi

# --- GPU реально завис прямо сейчас? (поток драйвера в D-состоянии / X не отвечает) ---
gpu_hung() {
    ps -eo stat=,comm= | awk '$2 == "pvr_defer_free" && $1 ~ /^D/ {f=1} END {exit !f}' && return 0
    DISPLAY="$DISPLAY" XAUTHORITY="$XAUTHORITY" timeout 6 xset q >/dev/null 2>&1 || return 0
    return 1
}
if [ "${MURAMASA_IGNORE_GPU_HANG:-0}" != "1" ] && gpu_hung; then
    notify "GPU PowerVR сейчас в зависании. Перезагрузите плату — запуск только усугубит."
    exit 1
fi

# --- остатки прошлого запуска: только штатное закрытие ---
if [ "${MURAMASA_NO_KILL:-0}" != "1" ] && pgrep -x dolphin-emu >/dev/null; then
    echo "Закрываю прошлый Dolphin штатно: $(pgrep -x dolphin-emu | tr '\n' ' ')" >&2
    pkill -TERM -x dolphin-emu 2>/dev/null
    for _ in $(seq 10); do
        pgrep -x dolphin-emu >/dev/null || break
        sleep 0.5
    done
    # Dolphin игнорирует SIGTERM в игре — закрываем окно по-хорошему (WM_DELETE)
    if pgrep -x dolphin-emu >/dev/null && command -v xdotool >/dev/null; then
        for w in $(xdotool search --name "Dolphin \[master\]" 2>/dev/null); do
            xdotool windowclose "$w" 2>/dev/null
        done
        for _ in $(seq 20); do
            pgrep -x dolphin-emu >/dev/null || break
            sleep 0.5
        done
    fi
    if pgrep -x dolphin-emu >/dev/null; then
        notify "Dolphin не закрывается штатно. Перезагрузите плату: жёсткое убийство снова повесит GPU."
        exit 1
    fi
fi

{
    echo
    echo "=== $(date '+%F %T') запуск Muramasa (память до $MEM_MAX) ==="
} >> "$LOG"

ARGS=(-v Vulkan --exec="$ISO")

# --- лимит памяти: игра в отдельном scope, рабочий стол вне него ---
if [ "${MURAMASA_NO_LIMIT:-0}" != "1" ] && command -v systemd-run >/dev/null \
   && systemd-run --user --scope --quiet -p MemoryMax="$MEM_MAX" -p MemorySwapMax=1G -- /bin/true 2>/dev/null; then
    exec systemd-run --user --scope --quiet \
        -p MemoryMax="$MEM_MAX" -p MemorySwapMax=1G \
        --setenv=DISPLAY="$DISPLAY" --setenv=XAUTHORITY="$XAUTHORITY" \
        -- dolphin-emu "${ARGS[@]}" >> "$LOG" 2>&1
fi

exec dolphin-emu "${ARGS[@]}" >> "$LOG" 2>&1
