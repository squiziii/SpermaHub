# SpermaHub — заметки для агентов

## Что это
Лёгкое меню под Matcha LuaVM. Точка входа — `loader.lua`, он тянет `leet_gui.lua`.
Запуск в игре (Matcha → Lua VM):

```lua
loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader.lua?v=1"))()
```

## Что внутри (`leet_gui.lua`)
Вкладка «SpermaHub» — **Баритон**: бот, который сам ищет игроков, идёт к ним и убивает.
Старые функции (чекер АЧ, дамп кода, ноуклип, спуфер) удалены. Живой код — `loopTick`
(`brainTick`, `cameraTick`, `triggerTick`, `espTick`, `hudTick`).
Цикл висит на `RunService:BindToRenderStep("SpermaHubBaritone", Enum.RenderPriority.Character.Value + 1, ...)`,
а не на `RenderStepped`: иначе штатный контроллер Roblox перебивает `Humanoid:Move`, а камера — `Camera.CFrame`.
При выгрузке — `UnbindFromRenderStep`.

Секция «БАРИТОН» (Left):
- `baritone` — главный тоггл охоты (по умолчанию выкл). Пока выкл, мозг не работает; ESP живёт отдельно.
- «Мозг»: `esp_on` (боксы, имя + дистанция, HP-бар), `trigger_on` (триггер-бот), `aim_on` (аимбот), `wasd_on` (сам идёт к цели).
- `pillar_on` — «Цель высоко: ставить блоки под себя»; `break_on` — «Цель за стеной: ломать стену».
- `hud_on` — 5 строк `Drawing.new("Text")` слева сверху: статус/цель/режим, мозг, стройка и инструменты, счёт (блоки/удары по стене/удары по цели), камера/ошибка.
- Кнопка «Выгрузить» → `_G.__SPERMAHUB_CLEANUP`.

Секция «НАСТРОЙКИ БАРИТОНА» (Right): `hunt_range` (10–1000, 300), `aim_smooth` (5–100%, 35),
`trigger_range` (3–100, 25), `trigger_fov` (10–500 px, 120), `trigger_delay` (0–1000 мс, 80),
`place_delay` (50–1000 мс, 150), `break_delay` (50–1000 мс, 150),
`block_name` и `break_name` — имена инструментов (пусто = автопоиск по словам).

Как работает мозг:
- Цель — ближайший живой игрок (не LocalPlayer) в радиусе `hunt_range`; текущая цель держится, пока не появится заметно ближе (×1.2).
- Аим: `cameraTick` на время работы баритона ставит `CameraType.Scriptable` (`ensureScriptable`), каждый кадр ставит камеру в голову и крутит её к голове цели (yaw/pitch, сглаживание `aim_smooth`), при выключении возвращает сохранённый `CameraType`. Позиция камеры следует за головой, потому что Scriptable-камера сама за персонажем не ездит.
- Триггер: когда голова цели в радиусе `trigger_range` и её экранная точка ближе `trigger_fov` px к центру `ViewportSize`, раз в `trigger_delay` жмёт `mouse1click` (fallback `Tool:Activate`); в режимах стройки/ломки и при стене без инструмента (`breakPoint`) молчит; перед ударом `equipWeaponForAttack` меняет блок/кирку на оружие (`WEAPON_KEYS`).
- WASD: `moveStep` → `Humanoid:Move(dir, false)` (fallback `Humanoid:MoveTo`) к точке пути; в режимах ломки/стройки `stopMove` шлёт `Move(0)`, чтобы персонаж стоял. Если есть `PathfindingService`, путь пересчитывается раз в 0.6 с и ведёт по waypoints (прыжковые waypoints → `Humanoid.Jump = true`), иначе идёт напрямую; путь сбрасывается (`resetPath`) при смене цели, потере цели, входе в ломку/стройку и выключении. Прыгает, если цель выше или скорость < 1.5 дольше 0.35 с. Высота цели `dy` считается по `HumanoidRootPart` цели, а не по голове.
- Стена: `castWall` — луч из своей головы в голову цели (`RaycastParams` с исключением своего и чужого персонажа); пол/ступенька (Normal.Y > 0.7) стеной не считается. Если луч упёрся раньше цели — ищет инструмент по `BREAK_KEYS` (Pickaxe/Кирка/Drill/Hammer/Топор/...), берёт в руку, наводит камеру и бьёт `Tool:Activate` раз в `break_delay`, только когда камера уже смотрит в точку (`camAimsAt`, 12°); ходьба стоит (`stopMove`). Нет инструмента — идёт дальше (в обход/в упор), HUD подсказывает.
- Высоко: при `dy > 4` студа и `pillar_on` ищет блок по `BLOCK_KEYS` (Block/Блок/Brick/Place/Построй/...), берёт в руку, смотрит вниз (`groundBelow` — луч вниз, иначе точка на 3 студа ниже), раз в `place_delay` активирует инструмент (тоже только после наведения камеры, `camAimsAt`) и прыгает. Нет блока — прыгает и идёт вперёд (если `wasd_on`), режим `walk`, камера смотрит на цель.
- Инструменты ищутся среди `Tool` в персонаже и `Backpack` (`collectTools` / `findTool`, `equipTool` через `Humanoid:EquipTool` + fallback `Parent = char`). `fold` опускает и кириллицу (`string.lower` её не трогает; есть кэш `FOLD_CACHE`). Имя в поле ввода не пустое → ищем только его (без авто-подбора), пусто → ключи. `HELD` помнит взятый инструмент.
- ESP: `Drawing` Square/Text на каждого игрока (как в Minecraft): чёрно-белый бокс, имя + дистанция, HP-бар; `WorldToViewportPoint` читается терпимо к 2 и 3 возвращаемым значениям (`w2vp`).

## Прочее
- `leet_obf.lua` — обфусцированная копия меню (Prometheus: шифрование строк, constant array, control-flow flattening, числа выражениями; без VM и AntiTamper — на них экзекьюторы кидают "detected"). Пересобрать: `tools/build_obf.sh` (нужен `prometheus-lua`, конфиг `tools/prometheus.cfg.lua`). Запуск: `loadstring(httpget(".../leet_obf.lua?v=" .. os.time()))()`.
- `snipe_hub.lua` — отдельный исправленный Snipe For Animals Hub (аим крутит `Camera.CFrame` в `Scriptable`, мышь не двигается). К Баритону не относится, не удалять без просьбы.

## Правила
- Ветка: только `freebuff/92be46abb5d8f119bdfdcd1f`. `main` не трогать.
- Не править без просьбы: `click_bridge.lua`, `sperma.lua`, `sperma_src_rev35.lua`, `neverlose_gui.lua`, `snipe_hub.lua`.
- Лимит top-level locals ~200: новые locals внутри `do ... end`.
- После правок `leet_gui.lua`: `luau-compile`, `tools/bootcheck.py`, `.tmp/baritone_test.py`, пересборка `leet_obf.lua` и её bootcheck.

## Ограничения Matcha
- `Instance.new` — нет. Только `Drawing`, `UI.AddTab` и правка существующих объектов.
- `hookfunction` / `hookmetamethod` / `checkcaller` — нет.
- `task.delay` и `task.defer` — no-op. Замена: `task.spawn(function() wait(t); ... end)`.
- `game:HttpGet` — нет, только `httpget`.
- `task.spawn(fn, ...)` не передаёт аргументы.
- Файлы: только `.txt .lua .luau .json .cfg .dat .ini`.
- Не уверен в свойстве — ставь через `pcall`.
- `identifyexecutor()` и `setclipboard` вызывать через `pcall`/проверку типа.
- Блоки и ломка в Roblox делаются только инструментами самой игры (в `Backpack`), как и в старом Scaffold; универсальных «блоков» без поддержки игры нет.

## Проверка
- Синтаксис: `luau-compile --binary leet_gui.lua` (смотреть только exit code).
- Мок-загрузка (меню, виджеты, пара кадров): `/tmp/venv/bin/python tools/bootcheck.py leet_gui.lua` (нужен `pip install lupa` в venv).
  Установка: `curl -fsSL -o /tmp/luau.zip https://github.com/luau-lang/luau/releases/latest/download/luau-ubuntu.zip && unzip -o -q /tmp/luau.zip -d /tmp/luaubin`; `python3 -m venv /tmp/venv && /tmp/venv/bin/pip -q install lupa`.
- Мок-тест Баритона: `/tmp/venv/bin/python .tmp/baritone_test.py leet_gui.lua` (untracked, в репо не входит): ESP, Scriptable-камера и поворот к цели, WASD (`Humanoid:Move`), триггер-клики, ломка стены киркой с остановкой ходьбы, смена инструмента на оружие, ожидание наведения камеры перед блоком, блоки вверх с прыжком, кириллица в имени инструмента, возврат камеры и выгрузка. Мок `tools/rbxmock.lua` умеет `BindToRenderStep`/`UnbindFromRenderStep`: `RenderStepped:Fire` сначала запускает привязанные шаги по приоритету.
- Обфускация: `PATH=/workspace/homes/92be46abb5d8f119bdfdcd1f/.local/bin:$PATH bash tools/build_obf.sh`, затем `bootcheck.py leet_obf.lua`.
- Живого Roblox и Matcha в облаке нет: поведение (реальные блоки/ломка в конкретной игре) проверяет пользователь.
