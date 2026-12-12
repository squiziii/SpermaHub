# SpermaHub — заметки для агентов

## Что это
Roblox-хаб автофармов под Matcha LuaVM. Точка входа — `loader.lua`, он тянет `leet_gui.lua`.
Запуск в игре (Matcha → Lua VM):

```lua
loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader.lua?v=1"))()
```

## Что внутри
- Логин `leet` / `1337`.
- Реестр фармов `FARMS[placeId] = { name, run(ctx) }`.
- Встроен фарм монет MM2 (PlaceId 142823291): ищет `CoinContainer` в модели карты, берёт ближайшую монету (Touch-часть), телепортирует `HumanoidRootPart` на неё и дергает `firetouchinterest`, если он есть.
- Инструменты: скорость ходьбы, ноклип, невидимость, телепорт к ближайшему игроку.
- JSON-конфиги (`writefile` / `readfile`), запуск Lua-кода, выгрузка.

Аимбота, сайлента, триггера, хитбоксов, ESP и визуалов больше нет. Не возвращать без прямой просьбы.

## Как добавить фарм
Фарм — это функция для конкретного PlaceId:

```lua
setFarm(142823291, "MM2", function(ctx)
    if ctx.stop() then return end
    local p, dist = ctx.nearest(50)
    if p then ctx.walk(ctx.root(p).Position) end
end)
```

`ctx`: `delay` (сек), `alive`, `root`, `hum`, `nearest(maxDist)`, `tp(pos)`, `walk(pos)`, `click()`, `status(text)`, `now()`, `stop()`.
Шаг вызывается раз в `farm_delay` мс, ошибка внутри `run` выключает фарм и пишет статус.

Если экзекьютор не Matcha, этот файл не запустится: там нет `Instance.new`, хуков и ScreenGui.

## Правила
- Ветка: только `freebuff/92be46abb5d8f119bdfdcd1f`. `main` не трогать.
- Не править без просьбы: `click_bridge.lua`, `sperma.lua`, `sperma_src_rev35.lua`, `neverlose_gui.lua`.
- Лимит top-level locals ~200: новые locals внутри `do ... end`.

## Ограничения Matcha (важно для фармов)
- `Instance.new` — нет. Только `Drawing`, `UI.AddTab` и правка существующих объектов.
- `hookfunction` / `hookmetamethod` / `checkcaller` — нет.
- `task.delay` и `task.defer` — no-op. Замена: `task.spawn(function() wait(t); ... end)`.
- `game:HttpGet` — нет, только `httpget`.
- `task.spawn(fn, ...)` не передаёт аргументы.
- Файлы: только `.txt .lua .luau .json .cfg .dat .ini`.
- `setfflag` — заглушка, инвиз только через `Transparency` + `LocalTransparencyModifier`.
- Не уверен в свойстве — ставь через `pcall`.
- Ввод: `iskeypressed(vk)`, `ismouse1pressed()`, `mouse1click()`.

## Проверка
- Синтаксис: `luau-compile --binary leet_gui.lua` (смотреть только exit code, вывод бинарный).
  Установка: `curl -fsSL -o /tmp/luau.zip https://github.com/luau-lang/luau/releases/latest/download/luau-ubuntu.zip && unzip -o -q /tmp/luau.zip -d /tmp/luaubin`
- Живого Roblox и Matcha в облаке нет: поведение проверяет пользователь.
