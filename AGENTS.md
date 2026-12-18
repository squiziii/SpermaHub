# SpermaHub — заметки для агентов

## Что это
Лёгкое меню под Matcha LuaVM. Точка входа — `loader.lua`, он тянет `leet_gui.lua`.
Запуск в игре (Matcha → Lua VM):

```lua
loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader.lua?v=1"))()
```

## Что внутри
- Чекер античитов Roblox (секция «ЧЕКЕР АНТИЧИТА», код в `local SCAN`/`scanNow`/`composeLines`/`probeExecutor`): сканирует `workspace`, `ReplicatedStorage`, `ReplicatedFirst`, `PlayerScripts`, `PlayerGui`. Ищет игровые АЧ Roblox по именам (AntiCheat, Sentinel, Krypton, Aegis, Kronos, Cubic, Vanguard, BattlEye, EAC, Hyperion/Byfron, Watchdog, Honeypot, Canary, Detector, Cheat и т.п.) среди `LocalScript`/`Script`/`ModuleScript`, `RemoteEvent`/`RemoteFunction`/`UnreliableRemoteEvent`, а среди частей/моделей — только сильные сигнатуры. `probeExecutor()` проверяет глобалы экзекьютора (`getgenv`, `hookfunction`, `getrawmetatable`, `syn` и т.д. из `EXEC_NAMES`) — это то, по чему клиентские проверки палят эксплойт. Плюс детекторы аномалий: `WalkSpeed` ≠ 16, `JumpPower` ≠ 50, HP, гравитация ≠ 196.2, скорость > 60. Считает риск (сумма рисков найденных сигнатур) и вердикт: «АЧ не найден» / «слабые признаки» / «средний риск» / «высокий риск». Hyperion/Byfron — платформенный анти-тампер Roblox, в иерархии плейса его нет и из Lua он не отключается; это написано в меню. Авто-скан (`ac_auto`, `ac_interval`), кнопки «Сканировать сейчас», «Отчёт в уведомление», «Скопировать отчёт» (`setclipboard`). Копируемый отчёт прогоняется через `toAscii` (транслит кириллицы + `× • —` → ASCII) — в буфере и консоли нет кракозябр; на экране и в уведомлениях остаётся русский.
- Дамп кода АЧ (кнопки «Слить код АЧ в файл (sperma_ac_dump.txt)» и «Код АЧ в буфер обмена», `dumpAcCode`/`scriptSource`): по найденным `SCAN.scripts` пробует `inst.Source`, затем `decompile`, `getscriptsource`, `dumpstring`, `getscriptbytecode`, затем окружение через `getsenv` (список ключей); пишет всё в `sperma_ac_dump.txt` через `writefile`, если он есть, и/или в буфер. Недоступные исходники помечаются в файле.
- Панель отчёта: до 16 строк `Drawing.new("Text")` в левом верхнем углу, тоггл `ac_hud`; 1-я строка — вердикт и риск, 2-я — состояние ноуклипа и счётчики, 3-я — платформа Hyperion/Byfron, имя экзекьютора и число его следов, 4-я — итог дампа кода (если запускался), далее находки и аномалии (первой строкой — «Экзекьютор виден проверкам»).
- Спуфер / бупас удалён по просьбе (кнопки HALF/FULL/ВЫКЛ, `SPOOF`, `applySpoof`, `ac_mode` и т.п. убраны). Не возвращать без прямой просьбы.
- Ноуклип (тоггл `noclip`, секция «НОУКЛИП», `local NOCLIP`, `applyNoclip` в Heartbeat): всем `BasePart` персонажа ставит `CanCollide = false`, исходные значения запоминает; при выключении тоггла или `_G.__SPERMAHUB_CLEANUP` возвращает `CanCollide`. В строке 2 панели — состояние ноуклипа и счётчики.
- `snipe_hub.lua` — исправленный Snipe For Animals Hub (прислан пользователем): аим в Legit-режиме крутит `Camera.CFrame` через `CFrame.lookAt` + lerp, мышь/курсор не двигаются (`mousemoverel` в аиме и анти-АФК убран), свой `WorldToScreen` через `Camera:WorldToViewportPoint`. Пока аим активен, камера переводится в `CameraType.Scriptable` (`setCameraAim`), чтобы штатная камера Roblox не перебивала `Camera.CFrame`; после выключения аима/выгрузки возвращается прежний `CameraType`.
- `leet_obf.lua` — обфусцированная копия меню (Prometheus: шифрование строк, constant array, control-flow flattening, числа выражениями; без VM и AntiTamper — на них экзекьюторы кидают "detected"). Пересобрать: `tools/build_obf.sh` (нужен `prometheus-lua`, конфиг `tools/prometheus.cfg.lua`). Запуск: `loadstring(httpget(".../leet_obf.lua?v=" .. os.time()))()`.

ESP, мейса, заряда ветра, Crystal Aura, логина, автофармов, аимбота и прочих функций нет в `leet_gui.lua` (ноуклип есть по просьбе). Snipe-хаб живёт отдельно в `snipe_hub.lua`.

## Правила
- Ветка: только `freebuff/92be46abb5d8f119bdfdcd1f`. `main` не трогать.
- Не править без просьбы: `click_bridge.lua`, `sperma.lua`, `sperma_src_rev35.lua`, `neverlose_gui.lua`.
- Лимит top-level locals ~200: новые locals внутри `do ... end`.

## Ограничения Matcha
- `Instance.new` — нет. Только `Drawing`, `UI.AddTab` и правка существующих объектов.
- `hookfunction` / `hookmetamethod` / `checkcaller` — нет.
- `task.delay` и `task.defer` — no-op. Замена: `task.spawn(function() wait(t); ... end)`.
- `game:HttpGet` — нет, только `httpget`.
- `task.spawn(fn, ...)` не передаёт аргументы.
- Файлы: только `.txt .lua .luau .json .cfg .dat .ini`.
- Не уверен в свойстве — ставь через `pcall`.
- `identifyexecutor()` и `setclipboard` вызывать через `pcall`/проверку типа.

## Проверка
- Синтаксис: `luau-compile --binary leet_gui.lua` (смотреть только exit code, вывод бинарный).
- Мок-загрузка (меню, виджеты, пара кадров): `/tmp/venv/bin/python tools/bootcheck.py leet_obf.lua` (нужен `pip install lupa` в venv).
  Установка: `curl -fsSL -o /tmp/luau.zip https://github.com/luau-lang/luau/releases/latest/download/luau-ubuntu.zip && unzip -o -q /tmp/luau.zip -d /tmp/luaubin`
- Мок-тест чекера/ноуклипа: `/tmp/venv/bin/python .tmp/ac_test.py leet_gui.lua` (untracked, в репо не входит).
- Синтаксис `snipe_hub.lua`: `luau-compile --binary snipe_hub.lua`.
- Мок-тест `snipe_hub.lua`: `/tmp/venv/bin/python .tmp/snipe_test.py snipe_hub.lua` (untracked): камера Scriptable во время аима, CFrame поворачивается к цели, `mousemoverel` не вызывается, после выключения — снова Custom.
- Живого Roblox и Matcha в облаке нет: поведение проверяет пользователь.
