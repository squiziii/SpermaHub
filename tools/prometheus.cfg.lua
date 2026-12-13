-- Конфиг Prometheus для сборки leet_obf.lua (Luau).
-- Сборка: prometheus-lua --config tools/prometheus.cfg.lua --LuaU --out leet_obf.lua leet_gui.lua
return {
    LuaVersion = "LuaU",
    VarNamePrefix = "",
    NameGenerator = "MangledShuffled",
    PrettyPrint = false,
    Steps = {
        { Name = "Vmify", Settings = {} },
        { Name = "EncryptStrings", Settings = { HoistVmStrings = true } },
        { Name = "AntiTamper", Settings = { UseDebug = false } },
        {
            Name = "ConstantArray",
            Settings = {
                Threshold = 1,
                StringsOnly = true,
                Shuffle = true,
                Rotate = true,
                LocalWrapperThreshold = 0,
            },
        },
        { Name = "Cff", Settings = { ExcludeVm = true } },
        { Name = "NumbersToExpressions", Settings = {} },
    },
}
