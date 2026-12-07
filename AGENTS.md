# SpermaHub / 1337 MM2 — заметки для агентов

## Что это
Roblox-хаб. Точка входа — `loader.lua`, он тянет `leet_gui.lua` (всё меню, ESP, аим, киллаура, инвиз, винлокеры).
Запуск в игре:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader.lua?v=1"))()
```

## Правила
- Ветка: только `freebuff/92be46abb5d8f119bdfdcd1f`. `main` не трогать.
- Не править без просьбы: `click_bridge.lua`, `sperma.lua`, `sperma_src_rev35.lua`.
- `neverlose_gui.lua`: только `Instance` + `TweenService` (никаких внешних API/Drawing).
- `leet_gui.lua`: не вырезать систему Lua/конфигов/визуалов. Логин `leet` / `1337`. Курсор — синий, 2px.
- Инвиз должен быть настоящим (Transparency + десинк `WorldStepMax`), без локального визуального обмана.
- Лимит top-level locals в `leet_gui.lua` ~200: новые locals внутри `do ... end` и переиспользование существующих.

## Экзекьютор (sUNC, проверено пользователем)
Результат тестов инжектора: **100% по всем группам**, все проверки прошли.

| Группа | Покрытие | Что есть |
| --- | --- | --- |
| Cache | 3/3 | `cache.iscached`, `cache.invalidate`, `cache.replace` |
| Cryptography | 2/2 | `base64_encode`, `base64_decode` |
| Signals | 2/2 | `replicatesignal`, `firesignal` |
| Environment | 1/1 | `filtergc` |
| Unknown Library | 1/1 | `decompile` |
| WebSocket | 1/1 | `WebSocket.connect` |
| Filesystem | 10/10 | `makefolder`, `delfile`, `isfolder`, `readfile`, `delfolder`, `writefile`, `isfile`, `listFiles`, `appendfile`, `loadfile` |
| Drawing | 6/6 | `Drawing.Fonts`, `Drawing.new`, `setrenderproperty`, `getrenderproperty`, `cleardrawcache`, `isrenderobj` |
| Metatable | 6/6 | `getrawmetatable`, `hookmetamethod`, `setrawmetatable`, `getnamecallmethod`, `setreadonly`, `isreadonly` |
| Miscellaneous | 4/4 | `request`, `lz4compress`, `lz4decompress`, `identifyexecutor` |
| Instances | 15/15 | `isscriptable`, `sethiddenproperty`, `setscriptable`, `gethiddenproperty`, `fireclickdetector`, `getnilinstances`, `getcustomasset`, `getconnections`, `cloneref`, `compareinstances`, `fireproximityprompt`, `gethui`, `getinstances`, `getcallbackvalue`, `firetouchinterest` |
| Scripts | 13/13 | `getscriptbytecode`, `setthreadidentity`, `getscripts`, `getthreadidentity`, `getscriptclosure`, `getrunningscripts`, `getgc`, `getrenv`, `getloadedmodules`, `getscriptfromthread`, `getscripthash`, `getsenv`, `getgenv` |
| Closures | 11/11 | `iscclosure`, `checkcaller`, `islclosure`, `restorefunction`, `loadstring`, `hookfunction`, `isexecutorclosure`, `getfunctionhash`, `getcallingscript`, `clonefunction`, `newcclosure` |
| Debug | 11/11 | `debug.setconstant`, `debug.getprotos`, `debug.getupvalues`, `debug.getproto`, `debug.setupvalue`, `debug.getupvalue`, `debug.getinfo`, `debug.setstack`, `debug.getstack`, `debug.getconstant`, `debug.getconstants` |

Практический вывод: silent aim / киллаура на `hookmetamethod(game, "__index"/"__namecall")` + `newcclosure` + `checkcaller` — рабочий вариант, ослабленные фолбэки не нужны. Drawing, файлы конфигов (`writefile`/`readfile`/`isfile`) и `request` можно использовать напрямую.
При старте `leet_gui.lua` печатает в консоль имя экзекьютора и наличие хуков/Drawing/файлов.

## Проверка
- Синтаксис Luau: `luau-compile --binary leet_gui.lua` (смотреть только exit code; вывод бинарный).
  Установка при необходимости: `curl -fsSL -o /tmp/luau.zip https://github.com/luau-lang/luau/releases/latest/download/luau-ubuntu.zip && unzip -o -q /tmp/luau.zip -d /tmp/luaubin`
- Моки для оффлайн-прогона лежат в `tools/` (`rbxmock.lua`, `quickcheck.py`, `runsim.py`) — для старых `sperma*.lua`, не для `leet_gui.lua`.
- Живой Roblox недоступен в облаке: поведение в игре проверяет только пользователь.
