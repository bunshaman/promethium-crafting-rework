data:extend{
    {
        type = "string-setting",
        name = "formula",
        setting_type = "runtime-global",
        default_value = "diminishing-returns",
        allowed_values = {
            "diminishing-returns",
            "exponential",
            "quadratic",
            "linear",
            "constant",
            "custom"
        },
        order = "b"
    }, {
        type = "string-setting",
        name = "custom-formula",
        setting_type = "runtime-global",
        default_value = "(9*distance/100000)^(1/3)",
        order = "c"
    }, {
        type = "int-setting",
        name = "promethium-science-pack-stack-size",
        setting_type = "startup",
        default_value = 200,
        order = "d"
    }, {
        type = "int-setting",
        name = "biter-egg-stack-size",
        setting_type = "startup",
        default_value = 100,
        order = "e"
    }, {
        type = "double-setting",
        name = "egg-spoil-time",
        setting_type = "startup",
        default_value = 30,
        order = "f"
    }
}
