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

- прописали в `GFX.ini` набор «оптимизаций» (`EFBToTextureEnable`, `EFBAccessEnable`, `EFBEmulateFormatChanges`, `EnableGPUTextureDecoding`, `FastDepthCalc`, `XFBEnable`). Позже выяснилось, что почти все они — **дефолтные значения**, то есть на картинку не влияли, а ключа `XFBEnable` в Dolphin 2503 вообще нет;
- FPS не вырос, а **упал**: 60 → 53 → 35 → 17,8 → **3,4** в тех же сценах;
- дважды повис весь рабочий стол. В журнале ядра:

```
08.12 00:29  Recovery 1: PID = 16191 / Emuthread - Sta, frame = 1307, Guilty Lockup
08.12 00:59  Recovery 1: PID = 19452 / Emuthread - Sta, frame = 1096, Guilty Lockup
              BIF0 - FAULT
              PVR DBG: START (High) … RGX Firmware CCB … RGX Errors: WGP:0, TRP:0
```

`BIF0 - FAULT` — ошибка доступа на стороне GPU; трактуем её как сбой адресации в контексте Dolphin. После этого драйвер PowerVR встал вместе с Xorg. Виновник в обоих случаях — поток эмуляции (`Emuthread`).

Важно: строк `RGXPollForGPCommandCompletion timeout` и `forced idle` в нашем журнале **не было** — если ищете причину, ищите `Guilty Lockup` и `BIF0 - FAULT`.

Вывод, который стоит запомнить: **на PowerVR чем «умнее» настройки графики, тем ближе зависание, а выигрыша по FPS они не дают**. Эталон — минимальный `GFX.ini`: только `Backend = Vulkan` и счётчик FPS. Всё остальное Dolphin делает по умолчанию.

## Что понадобится

- Orange Pi 4 Pro (A733), Debian 13 (trixie), ядро `6.6.98-sun60iw2`. Проверено на **12 ГБ**; на 8-гиговой плате уменьшите `MURAMASA_MEM_MAX` (по умолчанию 5G — запаса останется мало);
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
| OpenGL | Mesa 25.0.7 (zink) — **не используется**: по опыту эксплуатации даёт чёрный экран; целенаправленно в этой сессии не перепроверяли |
| Сессия | X11, `DISPLAY=:0`, `XAUTHORITY=~/.Xauthority`, MATE (marco) |

## Часть 1. Установка Dolphin

```bash
sudo apt update
sudo apt install -y dolphin-emu dolphin-emu-data libxcb-cursor0 vulkan-tools
```

`libxcb-cursor0` обязателен: без него Qt-интерфейс Dolphin не стартует. В логе сначала появляется настоящая причина — `xcb: Could not initialize xcb-cursor`, а уже следом `Could not load the Qt platform plugin "xcb"`.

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

Почему не трогаем остальное. Dolphin не переписывает в файл то, что совпадает с дефолтом. В нашем `GFX.ini` лежат только две строки — значит остальные параметры действительно на дефолтах, и дописывать `EFBToTextureEnable`, `FastDepthCalc`, `EnableGPUTextureDecoding` бессмысленно: это те же значения. (Правило не абсолютное: в `Dolphin.ini` у нас есть `SkipIdle = True`, хотя по исходникам это тоже дефолт.)

Что реально пробовали в погоне за FPS:

| Что меняли | Результат |
|---|---|
| `Overclock` 0.5 и 0.6 (недоклок CPU консоли) | выигрыша нет; 0.6 оставлен, 0.5 не проверялся отдельно |
| `AudioLatency` (буфер звука) | влияет на звук, не на FPS |
| Явная запись `EFBToTextureEnable` / `EFBAccessEnable` / `EFBEmulateFormatChanges` / `EnableGPUTextureDecoding` / `FastDepthCalc` / `ShaderCompilationMode` | это **дефолтные значения**; запись в конфиг ничего не меняет |
| `XFBEnable` | **такого ключа в Dolphin 2503 нет** — строка игнорируется (проверено: `strings dolphin-emu` не содержит его) |
| `InternalResolution` / `AntiAliasing` выше нативного | ожидание: просадка и риск lockup (целенаправленно не мерили) |

Итог эксперимента: FPS не вырос, а в тех же сценах упал до **17,8** и **3,4**, после чего дважды случился `Guilty Lockup`. Какой именно ключ это вызвал — сказать нельзя: меняли несколько параметров сразу, а часть записанных ключей вообще ничего не меняла. Поэтому эталон — не «набор хитрых значений», а **минимальный конфиг**: меньше полей — меньше поводов для сюрпризов.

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
- `Overclock = 0.6` — эмуляция CPU консоли на 60 % частоты: меньше нагрузки, для Muramasa хватает. A/B-теста «0.6 против 1.0» не делали: 0.6 стоял в том состоянии, где было 60 FPS;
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

Правки конфигов делайте при **закрытом** Dolphin: при выходе он перезаписывает `GFX.ini` и `Dolphin.ini`, и изменения, сделанные «на живом», молча потеряются.

Боевой лаунчер — `scripts/muramasa.sh` (ставится в `~/.local/bin/`). Он делает то, чего не хватало в ручном запуске:

1. **`flock`** — только один экземпляр: два Dolphin одновременно валили GPU;
2. **проверка зависания** — если поток `pvr_defer_free` в D-состоянии или X не отвечает на `xset q`, игра не стартует;
3. **штатное закрытие прошлого Dolphin** — `SIGTERM`, затем `xdotool windowclose`. Если процесс не закрылся, скрипт **отказывается запускать игру** и просит перезагрузить плату — это главная защита, а не «закрывает по-хорошему». `kill -9` запрещён: убитый посреди кадра эмулятор оставляет GPU-контекст в драйвере, и следующий запуск вешает плату;
4. **проверка зависания** — `pvr_defer_free` в состоянии `D` **или** `xset q` с таймаутом 6 с;
5. **лимит памяти** — `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=1G`: при утечке умирает игра, а не рабочий стол;
6. **замок** — `$XDG_RUNTIME_DIR/muramasa.lock` (fallback `/tmp`), чтобы не запустились два экземпляра;
7. **уведомление** — при отказе вызывается `notify-send`, причина видна на экране, а не «ничего не произошло»;
8. лог `/tmp/dolphin-muramasa.log`.

```bash
install -m 755 scripts/muramasa.sh ~/.local/bin/muramasa.sh
MURAMASA_ISO="$HOME/Games/wii/...iso" ~/.local/bin/muramasa.sh
```

Переменные: `MURAMASA_ISO` (путь к образу, по умолчанию `~/Games/wii/Muramasa - The Demon Blade (USA).iso`), `MURAMASA_MEM_MAX` (лимит памяти, по умолчанию `5G`), обходы — `MURAMASA_NO_LIMIT=1`, `MURAMASA_NO_KILL=1`, `MURAMASA_IGNORE_GPU_HANG=1`.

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
| Чёрный экран в игре | выбран OpenGL/zink (по опыту; отдельного теста в сессии 08.12 не было) | только `-v Vulkan` |
| `vulkaninfo` не видит устройство | нет ICD PowerVR | проверить `/usr/share/vulkan/icd.d/img_icd.json` |
| FPS упал после «оптимизаций» | EFB-хаки и GPU-декодирование | вернуть эталонный `GFX.ini` (43 байта) |
| Плата зависла после игры | `Guilty Lockup` в драйвере | штатное закрытие → ожидание → перезагрузка |
| Второй запуск вешает систему | прошлый Dolphin убит `kill -9` | перезагрузить, дальше запускать только через `muramasa.sh` |

## Альтернативы

- **Raspberry Pi 5** — ожидание: заметно быстрее в эмуляции Wii/GameCube (на этой плате не мерили);
- **программный рендер Dolphin** — ожидание: стабильнее по драйверу, но порядка 10–15 FPS (не мерили);
- **репаки ISO** — не проверялись; используйте проверенный USA-дамп.

## Что не проверено

Честный список, чтобы не создавать ложной уверенности:

- **бой с активными эффектами** — отдельно не измеряли; цифра 30–40 FPS взята из практики Артёма;
- **`Overclock = 0.6` против `1.0`** — A/B-теста не было: 0.6 стоял в том состоянии, где было 60 FPS; что будет без недоклока, не мерили;
- **OpenGL/zink** — утверждение «даёт чёрный экран» пришло из практики эксплуатации, отдельного теста в сессии 08.12 не было;
- **репаки ISO** — не проверялись, инструкция написана под USA-дамп;
- **другие ревизии платы и ядра** — поведение драйвера PowerVR может отличаться.

## Полезные ссылки

- Dolphin Emulator: https://dolphin-emu.org/
- Dolphin wiki (настройки игр): https://wiki.dolphin-emu.org/
- Пакет Debian: https://packages.debian.org/trixie/dolphin-emu
- PowerVR Vulkan ICD в образе Orange Pi: `/usr/share/vulkan/icd.d/img_icd.json`

## Лицензия

MIT. Скрипты и настройки — как есть, без гарантий: на другой ревизии платы или ядра поведение драйвера PowerVR может отличаться.
