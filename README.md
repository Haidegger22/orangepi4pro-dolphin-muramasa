# 🎮 Muramasa на Orange Pi 4 Pro: Dolphin + Vulkan, стабильные 60 FPS

Запуск Wii-игры **Muramasa: The Demon Blade** на Orange Pi 4 Pro (Allwinner A733, GPU PowerVR BXM-4-64) через Dolphin с бэкендом Vulkan — с настройками, при которых плата не зависает.

```
  Orange Pi 4 Pro (A733, Debian 13)
  ┌──────────────────────────────────────────┐
  │  ISO (4,4 ГБ)                            │
  │        │                                 │
  │        ▼                                 │
  │  dolphin-emu 2503 ── Vulkan 1.3 ──► PowerVR BXM-4-64
  │        │                    (img_icd.json)
  │        ▼                                 │
  │  X11 (:0, 1024×600) ──► HDMI             │
  └──────────────────────────────────────────┘
```

## Почему так, а не иначе

Игра на этой плате уже работала: 60 FPS в меню, 30–40 в бою. Потом захотелось «ещё больше FPS» — и пошло по наклонной:

- включили EFB-хаки (`EFBToTextureEnable`, `EnableGPUTextureDecoding`, `FastDepthCalc`, `XFBEnable=False`, `ShaderCompilationMode=2`);
- FPS не вырос, а **упал**: 60 → 53 → 35 → 17,8 → **3,4** в тех же сценах;
- дважды повис весь рабочий стол. В журнале ядра:

```
Recovery 1: PID = 19452 / Emuthread - Sta, frame = 1096, Guilty Lockup
BIF0 - FAULT
PVR DBG: START (High)
```

GPU записал в невыделенную память, драйвер PowerVR встал вместе с Xorg. Виновник — поток эмуляции Dolphin (`Emuthread`), то есть именно GFX-нагрузка от хаков.

Вывод, который стоит запомнить: **на PowerVR чем «умнее» настройки графики, тем ближе зависание, а выигрыша по FPS они не дают**. Эталон — минимальный `GFX.ini`: только `Backend = Vulkan` и счётчик FPS. Всё остальное Dolphin делает по умолчанию.

## Что понадобится

- Orange Pi 4 Pro (A733, 8 ГБ и больше), Debian 13 (trixie), ядро `6.6.98-sun60iw2`;
- экран 1024×600 (проверено на панели `panel_1024x600`, 66,45 Гц), X11-сессия MATE;
- образ игры: **USA-дамп** `Muramasa - The Demon Blade (USA).iso`, 4,4 ГБ (репаки не проверялись);
- интернет для `apt`.

Проверено на:

| Параметр | Значение |
|---|---|
| ОС | Orange Pi 1.1.0 Trixie, Debian 13, aarch64 |
| Ядро | 6.6.98-sun60iw2 |
| Dolphin | dolphin-emu 2503+dfsg-1+deb13u1 (apt, не сборка) |
| Vulkan | Instance 1.4.309, ICD `/usr/share/vulkan/icd.d/img_icd.json`, PowerVR B-Series BXM-4-64 MC1, apiVersion 1.3.277 |
| OpenGL | Mesa 25.0.7 (zink) — **не используется**: в Dolphin даёт чёрный экран |
| Сессия | X11, `DISPLAY=:0`, `XAUTHORITY=~/.Xauthority`, MATE (marco) |

## Часть 1. Установка Dolphin

```bash
sudo apt update
sudo apt install -y dolphin-emu dolphin-emu-data libxcb-cursor0 vulkan-tools
```

`libxcb-cursor0` обязателен: без него Qt-интерфейс Dolphin не стартует с ошибкой `Could not load the Qt platform plugin "xcb"`.

Проверка, что Vulkan виден и это именно PowerVR:

```bash
vulkaninfo --summary | grep -E "apiVersion|deviceName|driverName"
```

Ожидаемо:

```
apiVersion = 1.3.277
deviceName = PowerVR B-Series BXM-4-64 MC1
driverName = PowerVR B-Series Vulkan Driver
```

Если ICD не один или deviceName другой — дальше смысла нет, Dolphin либо не поднимется, либо отдаст чёрный экран.

## Часть 2. Настройки Dolphin

### GFX.ini — эталон (43 байта)

`~/.config/dolphin-emu/GFX.ini`:

```ini
[Settings]
Backend = Vulkan
ShowFPS = True
```

Всё остальное — значения по умолчанию. Файл лежит в репозитории: `configs/GFX.ini`.

Почему не трогаем остальное — таблица из практики:

| Настройка | Что даёт | Риск |
|---|---|---|
| `Backend = Vulkan` | единственный рабочий бэкенд на этой плате | — (обязательно) |
| `ShowFPS = True` | счётчик для замеров | нет |
| `InternalResolution = 1` | нативное 640×480, апскейла нет | повышение → просадка и риск lockup |
| `EFBToTextureEnable` / `EFBAccessEnable` / `EFBEmulateFormatChanges` | пытались выжать FPS | **FPS падал до 17,8 и 3,4**, затем `Guilty Lockup` |
| `EnableGPUTextureDecoding = True` | декодирование текстур на GPU | вклад в `BIF0 - FAULT` на PowerVR |
| `FastDepthCalc = True` | быстрый расчёт глубины | выигрыша нет, риск есть |
| `ShaderCompilationMode = 2` | асинхронная компиляция | стабильности не добавило |
| `XFBEnable = False` | отключение XFB | на части сцен ломает картинку |

### Dolphin.ini — ядро и звук

`~/.config/dolphin-emu/Dolphin.ini`, секции, которые важны:

```ini
[Core]
SkipIdle = True
OverclockEnable = True
Overclock = 0.6
CPUCore = 4
AudioStretch = True
AudioLatency = 15
AudioBackend = Cubeb
DSPHLE = True
DSPThread = True

[General]
ISOPath0 = <путь к папке с ISO>
RecursiveISOPaths = True
```

- `SkipIdle = True` — не эмулировать холостой цикл процессора консоли;
- `Overclock = 0.6` — эмуляция CPU консоли на 60 % частоты: меньше нагрузки, для Muramasa хватает;
- `CPUCore = 4` — JITARM64;
- `AudioLatency = 15` — без хрипов на встроенном звуке.

Готовый шаблон: `configs/Dolphin.ini` (путь к ISO заменить на свой).

## Часть 3. Запуск

Вручную:

```bash
DISPLAY=:0 XAUTHORITY="$HOME/.Xauthority" \
  dolphin-emu -v Vulkan --exec="$HOME/Games/wii/Muramasa - The Demon Blade (USA).iso"
```

`-v Vulkan` — бэкенд, `--exec=<ISO>` — сразу игра, без окна списка игр.

Боевой лаунчер — `scripts/muramasa.sh` (ставится в `~/.local/bin/`). Он делает то, чего не хватало в ручном запуске:

1. **`flock`** — только один экземпляр: два Dolphin одновременно валили GPU;
2. **проверка зависания** — если поток `pvr_defer_free` в D-состоянии или X не отвечает на `xset q`, игра не стартует;
3. **штатное закрытие прошлого Dolphin** — `SIGTERM`, затем `xdotool windowclose`; `kill -9` запрещён: убитый посреди кадра эмулятор оставляет GPU-контекст в драйвере, и следующий запуск вешает плату;
4. **лимит памяти** — `systemd-run --user --scope -p MemoryMax=5G`: при утечке умирает игра, а не рабочий стол;
5. лог `/tmp/dolphin-muramasa.log`.

```bash
install -m 755 scripts/muramasa.sh ~/.local/bin/muramasa.sh
MURAMASA_ISO="$HOME/Games/wii/...iso" ~/.local/bin/muramasa.sh
```

Обходы: `MURAMASA_NO_LIMIT=1`, `MURAMASA_NO_KILL=1`, `MURAMASA_IGNORE_GPU_HANG=1`, `MURAMASA_MEM_MAX=5G`.

## Часть 4. Замеры FPS

Метод: `ShowFPS = True`, счётчик в правом верхнем углу окна, значение читается со снимка экрана. Рендер — нативный (640×480), окно на экране 1024×600.

| Сцена | Эталонный конфиг | «Улучшенный» конфиг |
|---|---|---|
| Заставка / предупреждение Nintendo | **60,9** | 53,1 |
| Титры-меню («The Story of Momohime», «Opening Act») | **59,9–60,9** | 35,1 |
| Меню (проверено повторно 08.12, три кадра подряд) | **59,45 / 59,91 / 59,92** | — |
| Ранний геймплей | **59,9** | 17,8 |
| Тяжёлые сцены с эффектами | 30–40 (по отзывам Артёма) | 3,4 |
| Бой с активными эффектами | отдельно не измерено — остаётся дозакрыть | — |

Скриншоты: `screenshots/menu-60fps.png` (59,92), `screenshots/fps-montage.png` (сводка), `screenshots/bad-config-17fps.png`, `screenshots/bad-config-3fps.png` — как выглядит «улучшенный» конфиг.

## Часть 5. Если плата всё-таки зависла

Признаки:

- картинка замерла, мышь/клавиатура не отвечают;
- по ssh видно `pvr_defer_free` в состоянии `D`;
- в `dmesg`: `Recovery ... Guilty Lockup`, `BIF0 - FAULT`, дамп `PVR DBG`.

Порядок действий (от мягкого к жёсткому):

1. закрыть Dolphin штатно: `pkill -TERM -x dolphin-emu`, затем закрыть окно через `xdotool windowclose`;
2. подождать 5–10 минут: в одном случае драйвер отпустил GPU сам примерно через 11 минут;
3. если Xorg так и не отвечает — **перезагрузка платы**. Это единственный надёжный способ вернуть PowerVR в рабочее состояние.

Чего не делать:

- `kill -9` посреди кадра — оставляет GPU-контекст, следующий запуск снова вешает плату;
- запускать игру повторно сразу после зависания;
- держать два экземпляра Dolphin.

## Частые проблемы

| Проблема | Причина | Решение |
|---|---|---|
| `Could not load the Qt platform plugin "xcb"` | нет `libxcb-cursor0` | `sudo apt install libxcb-cursor0` |
| Чёрный экран в игре | выбран OpenGL/zink | только `-v Vulkan` |
| `vulkaninfo` не видит устройство | нет ICD PowerVR | проверить `/usr/share/vulkan/icd.d/img_icd.json` |
| FPS упал после «оптимизаций» | EFB-хаки и GPU-декодирование | вернуть эталонный `GFX.ini` (43 байта) |
| Плата зависла после игры | `Guilty Lockup` в драйвере | штатное закрытие → ожидание → перезагрузка |
| Второй запуск вешает систему | прошлый Dolphin убит `kill -9` | перезагрузить, дальше запускать только через `muramasa.sh` |

## Альтернативы

- **Raspberry Pi 5** — заметно быстрее в эмуляции Wii/GameCube, там Muramasa идёт стабильнее;
- **программный рендер Dolphin** — стабильнее по драйверу, но 10–15 FPS, играть нельзя;
- **репаки ISO** — не проверялись; используйте проверенный USA-дамп.

## Полезные ссылки

- Dolphin Emulator: https://dolphin-emu.org/
- Dolphin wiki (настройки игр): https://wiki.dolphin-emu.org/
- Пакет Debian: https://packages.debian.org/trixie/dolphin-emu
- PowerVR Vulkan ICD в образе Orange Pi: `/usr/share/vulkan/icd.d/img_icd.json`

## Лицензия

MIT. Скрипты и настройки — как есть, без гарантий: на другой ревизии платы или ядра поведение драйвера PowerVR может отличаться.
