# SpermaHub — заметки для агентов

## Что это
Лёгкое меню под Matcha LuaVM. Точка входа — `loader.lua`, он тянет `leet_gui.lua`.
Запуск в игре (Matcha → Lua VM):

```lua
loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader.lua?v=1"))()
```

## Что внутри
- ESP на игроков «как в Minecraft»: `Drawing`-боксы (чёрный + белый), ник над головой, полоса HP слева. Только другие игроки, живые. Тоггл `esp_on`.
- Авто мейс (`mace_on`): когда игрок падает (Velocity.Y < -1) и враг в радиусе `mace_range`, берёт предмет-мейс из рюкзака (если не в руке) и жмёт ЛКМ. Кулдаун 150 мс.
- Бинд (`wc_vk`, по умолчанию G): комбо «заряд ветра → мейс». Берёт предмет заряда ветра (`wc_name`, плюс синонимы: WindCharge, Ветряной заряд и т.п.), жмёт `Activate`/ЛКМ, ждёт `wc_delay` мс, берёт мейс (`mace_name`, плюс синонимы: Mace, Булава, Мейс и т.п.) и 3 секунды авто-кликает при падении рядом с игроком.
- Кнопка «Назначить бинд» — захватывает следующую нажатую клавишу/кнопку мыши (Esc — отмена). Нажатия ловятся через `iskeypressed(vk)` / `ismouse1pressed()`.
- Crystal Aura (порт Minecraft-модуля CrystalAuraPro) в секции «CRYSTAL AURA (Minecraft)»: тоггл `crystal_on` и свой бинд `ca_vk` (по умолчанию `*`, 0x2A). Логика в блоке `local CA = {} do ... end`: ищет предмет-кристалл (`ca_item` + синонимы crystal/кристалл), ставит его кликом у цели (кандидаты вокруг цели, оценка урона и «vibe», фильтры `minDmg`/`maxSelfDmg`/`vibeThreshold`/`wallRange`), через `placeDelay` кликает по появившемуся кристаллу в `breakRange` (через `breakDelay`), `multiPlace` — до 2 доп. кликов. Все настройки Java-модуля перенесены: PlaceMode/Rotate/Swing/Priority/Sync (кнопки-переключатели), диапазоны и задержки (слайдеры), MultiPlace, AntiSuicide, FacePlace, PredictMotion, InhibitFear, RenderGlow (бокс + подпись «vibe … | dmg …»), DebugVibes, SilentSwitch, PacketBananaFix. Rotate меняет `Camera.CFrame` (pcall), Swing OFFHAND/BOTH жмёт ПКМ (`keypress(0x02)`).
- `leet_obf.lua` — обфусцированная копия меню (Prometheus: шифрование строк, constant array, control-flow flattening, числа выражениями; без VM и AntiTamper — на них экзекьюторы кидают "detected"). Пересобрать: `tools/build_obf.sh` (нужен `prometheus-lua`, конфиг `tools/prometheus.cfg.lua`). Запуск: `loadstring(httpget(".../leet_obf.lua?v=" .. os.time()))()`.

Логина, автофармов, инструментов, аимбота, сайлента, триггера, хитбоксов и прочих функций нет. Не возвращать без прямой просьбы.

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
- Нажатия клавиш: `keypress(vk)` + `keyrelease(vk)`, VK-коды Windows (G = 0x47).
- Не уверен в свойстве — ставь через `pcall`.
- Ввод: `iskeypressed(vk)`, `ismouse1pressed()`, `mouse1click()`.

## Проверка
- Синтаксис: `luau-compile --binary leet_gui.lua` (смотреть только exit code, вывод бинарный).
- Мок-загрузка (меню, виджеты, пара кадров): `/tmp/venv/bin/python tools/bootcheck.py leet_obf.lua` (нужен `pip install lupa` в venv).
  Установка: `curl -fsSL -o /tmp/luau.zip https://github.com/luau-lang/luau/releases/latest/download/luau-ubuntu.zip && unzip -o -q /tmp/luau.zip -d /tmp/luaubin`
- Живого Roblox и Matcha в облаке нет: поведение проверяет пользователь.
