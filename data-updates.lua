data.raw["recipe"]["promethium-science-pack"]["maximum_productivity"] = 65535

if settings.startup["promethium-science-pack-stack-size"].value then
    data.raw["tool"]["promethium-science-pack"]["stack_size"] = math.abs(settings.startup["promethium-science-pack-stack-size"].value)
end

if settings.startup["biter-egg-stack-size"].value then
    data.raw["item"]["biter-egg"]["stack_size"] = math.abs(settings.startup["biter-egg-stack-size"].value)
end

if settings.startup["egg-spoil-time"].value then
    data.raw["item"]["biter-egg"].spoil_ticks = math.abs(settings.startup["egg-spoil-time"].value) * 60 * 60
end

-- Rework beacon
data:extend({
    {
        type = "beacon",
        name = "rework-beacon",
        energy_usage = "10W",
        flags = { "hide-alt-info", "not-blueprintable", "not-deconstructable", "not-on-map", "not-flammable", "not-repairable", "no-automated-item-removal", "no-automated-item-insertion" },
        energy_source =
        {
            type = "void",
        },
        base_picture =
        {
            filename = "__promethium-crafting-rework__/graphics/empty.png",
            width = 1,
            height = 1,
        },
        supply_area_distance = 0,
        distribution_effectivity = 1,
        module_slots = 16,
        allowed_effects = { "productivity" },
        selection_box = nil,
        collision_box = {{-0.1, -0.1}, {0.1, 0.1}},
		collision_mask = {layers = {}},
        icon = "__promethium-crafting-rework__/graphics/rework-beacon.png",
        hidden_in_factoriopedia = true
    }
})

--- Modules used for the invis-beacon
local module_effects = {"productivity"}
for i = 1, 16 do
    local effect_strength = math.min(2^(i-1), 2^15 - 2) / 100       --- Weird floating point error I assume, so -2 instead of -1

    local module = {
        type = "module",
        name = string.format("invis-module-%02i", i),
        icon = "__promethium-crafting-rework__/graphics/empty.png",
        icon_size = 1,
        flags = {"hide-from-bonus-gui"},
        subgroup = "module",
        category = "speed",
        tier = 0,
        stack_size = 1,
        effect = {},
        hidden = true,
        hidden_in_factoriopedia = true
    }
    for _, effect in ipairs(module_effects) do
        module.effect[effect] = effect_strength
    end
    data:extend({module})
end