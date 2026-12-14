# SpermaHub — заметки для агентов

## Что это
Лёгкое меню под Matcha LuaVM. Точка входа — `loader.lua`, он тянет `leet_gui.lua`.
Запуск в игре (Matcha → Lua VM):

```lua
loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader.lua?v=1"))()
```

## Что внутри
- Быстрая перезарядка (Da Hood, PlaceId 2788229376): при нуле патронов частит `R` (`keypress(0x52)`), задержка по слайдеру.
- Рапид фаер: частит `mouse1click()`, пока зажата ЛКМ (интервал по слайдеру).
- ИИ-помощник: поле «Запрос» + кнопка «Применить запрос». Разбирает фразы («включи рапид», «рапид 25», «перезарядка 30 мс», «перезарядка при 5 патронах», «выключи всё») и ставит значения в `C`, затем `push()` в UI. Это правила-ключевые слова, без сети; если задан ключ API — запрос уходит в облачную модель (см. ниже). Тест: `/tmp/venv/bin/python tools/aitest.py`.
- Облачный ИИ: `httppost` (Matcha синхронный `httppost(url, body, contentType, headers)`) в OpenRouter/любой OpenAI-совместимый URL (`C.ai_url`) с моделью `C.ai_model`. Ключ НЕ хранится в репозитории: вводится в поле «AI: ключ API», сохраняется в локальный `sperma_ai.txt` (`writefile`). Модель обязана вернуть JSON `{"say","set"}`, значения проходят проверку типов и диапазонов перед `push()`.
- JSON-конфиги (`writefile` / `readfile`), запуск Lua-кода, выгрузка.
- `leet_obf.lua` — обфусцированная копия меню (Prometheus: шифрование строк, constant array, control-flow flattening, числа выражениями; без VM и AntiTamper — на них экзекьюторы кидают "detected"). ~190 КБ. Пересобрать: `tools/build_obf.sh` (нужен `prometheus-lua`, конфиг `tools/prometheus.cfg.lua`). Запуск: `loadstring(httpget(".../leet_obf.lua?v=" .. os.time()))()`.

Логина, автофармов, инструментов, аимбота, сайлента, триггера, хитбоксов, ESP и визуалов нет. Не возвращать без прямой просьбы.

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
- Нажатия клавиш: `keypress(vk)` + `keyrelease(vk)`, VK-коды Windows (R = 0x52).
- Не уверен в свойстве — ставь через `pcall`.
- Ввод: `iskeypressed(vk)`, `ismouse1pressed()`, `mouse1click()`.

## Проверка
- Синтаксис: `luau-compile --binary leet_gui.lua` (смотреть только exit code, вывод бинарный).
- Мок-загрузка (меню, виджеты, пара кадров): `/tmp/venv/bin/python tools/bootcheck.py leet_obf.lua` (нужен `pip install lupa` в venv).
  Установка: `curl -fsSL -o /tmp/luau.zip https://github.com/luau-lang/luau/releases/latest/download/luau-ubuntu.zip && unzip -o -q /tmp/luau.zip -d /tmp/luaubin`
- Живого Roblox и Matcha в облаке нет: поведение проверяет пользователь.
