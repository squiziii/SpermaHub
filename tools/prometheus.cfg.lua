-- Конфиг Prometheus для сборки leet_obf.lua (Luau).
-- Без Vmify и AntiTamper: экзекьюторы на них ругаются ("detected").
-- Сборка: tools/build_obf.sh
return {
    LuaVersion = "LuaU",
    VarNamePrefix = "",
    NameGenerator = "MangledShuffled",
    PrettyPrint = false,
    Steps = {
        { Name = "EncryptStrings", Settings = {} },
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
        { Name = "Cff", Settings = {} },
        { Name = "NumbersToExpressions", Settings = {} },
    },
}
