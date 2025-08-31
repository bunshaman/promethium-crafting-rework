local beacon = {}
local distance_functions = {
    ["diminishing-returns"] = function(distance) return (3 * distance / 100000)^(1/2) end,
    ["exponential"] = function(distance) return math.exp(math.log(2)*distance / 150000)-1 end,
    ["quadratic"] = function(distance) return (math.sqrt(3) * distance / 300000)^2 end,
    ["linear"] = function(distance) return distance / 100000 end,
    ["constant"] = function(distance) return 3 end,
    ["custom"] = function(distance) return 0 end -- Placeholder
}
local handler = require("event_handler")
local Control = {}


-- Simple rounding function
function round(number, place)
    place = place or 0
    local factor = 10^place
    if number >= 0 then
        return math.floor(number / factor + 0.5) * factor
    else
        return math.ceil(number / factor - 0.5) * factor
    end
end


-- Converts a position into a string (for caching cause having a position key was being lame)
function serialize_position(pos)
    return pos.x .. "," .. pos.y
end


-- Function to load and cache the custom formula
function update_custom_formula()
    local custom_formula = settings.global["custom-formula"].value or "distance / 100000"
    local code = "return function(distance) return " .. custom_formula .. " end"

    local success, result = pcall(load(code))
    if success and type(result) == "function" then
        distance_functions["custom"] = result
    else
        distance_functions["custom"] = function(distance) return distance / 100000 end
    end
end

--- Credits to Quezler in the official Factorio Discord
--- @param number number # A 16 bit number
--- @return table bits # A 16 bit number represented in binary as a table. LSB to MSB
function extract_bits(number)
    number = math.floor(number)
    local bits = {}
    bits[1]     = bit32.band(number,     1) ~= 0 and 1 or 0
    bits[2]     = bit32.band(number,     2) ~= 0 and 1 or 0
    bits[3]     = bit32.band(number,     4) ~= 0 and 1 or 0
    bits[4]     = bit32.band(number,     8) ~= 0 and 1 or 0
    bits[5]     = bit32.band(number,    16) ~= 0 and 1 or 0
    bits[6]     = bit32.band(number,    32) ~= 0 and 1 or 0
    bits[7]     = bit32.band(number,    64) ~= 0 and 1 or 0
    bits[8]     = bit32.band(number,   128) ~= 0 and 1 or 0
    bits[9]     = bit32.band(number,   256) ~= 0 and 1 or 0
    bits[10]    = bit32.band(number,   512) ~= 0 and 1 or 0
    bits[11]    = bit32.band(number,  1024) ~= 0 and 1 or 0
    bits[12]    = bit32.band(number,  2048) ~= 0 and 1 or 0
    bits[13]    = bit32.band(number,  4096) ~= 0 and 1 or 0
    bits[14]    = bit32.band(number,  8192) ~= 0 and 1 or 0
    bits[15]    = bit32.band(number, 16384) ~= 0 and 1 or 0
    return bits
end

-- Runs on_init, establishes persistent variables
function establish_variables()
    storage.platforms = {}
    for name, stuff in pairs(game.surfaces) do
        if string.find(name, "platform-") then
            storage.platforms[name] = {
                module_counts = {
                    ["calculated_count"] = 0,
                    ["current_count"] = 0
                },
                beacon_cache = {},
                surface_details = stuff,
                index = stuff.index
            }

            cryoplants = stuff.find_entities_filtered{name = "cryogenic-plant"} 
            for _, cryoplant in pairs(cryoplants) do
                if cryoplant.get_recipe().name == "promethium-science-pack" then
                    create_beacon(cryoplant)
                end
            end
        end
    end
end


-- Caching all valid platforms -- on_surface_created
function cache_platform(event)
    local name = game.surfaces[event.surface_index].name
    if string.find(name, "platform-") then
        storage.platforms[name] = {
            module_counts = {
                ["calculated_count"] = 0,
                ["current_count"] = 0
            },
            beacon_cache = {},
            surface_details = game.surfaces[event.surface_index],
            index = event.surface_index
        }
    end
end


-- Removing a platform from the cache
function platform_deleted(event)
    for platform_name, platform in pairs(storage.platforms) do 
        if platform.index == event.surface_index then
            local name = platform_name
            storage.platforms[name] = nil
        end
    end
end


-- Helper function for updating beacons on a surface
function update_beacons(surface_name)
    for _, beacon in pairs(storage.platforms[surface_name].beacon_cache) do 
        if beacon.valid and (beacon.surface.name == surface_name) then
            adjust_modules(beacon)
        elseif beacon.valid == false then
            beacon = nil
        end
    end
end




-- Called every nth tick
function on_nth_tick()
    if storage.platforms then
        for surface_name, platform_cache in pairs(storage.platforms) do
            local platform = platform_cache.surface_details.platform
            if platform.last_visited_space_location ~= nil then -- A check for pre 2.0.25 saves
                local name = (platform.space_connection and platform.space_connection.name) or (platform.space_location and platform.space_location.name)
                if name == "solar-system-edge-shattered-planet"
                or name == "solar-system-edge"
                or name == "shattered-planet" then
                    -- Heading out to Shattered Planet
                    update_beacons(surface_name)
                end
            end
        end
    end
end


-- On building or removing an entity
function on_built_entity(event)
    local entity = event.entity
    if (entity.name == "cryogenic-plant" and entity.get_recipe() and entity.get_recipe().name == "promethium-science-pack") and string.find(entity.surface.name, "platform-")  then
        beacon = create_beacon(entity)
        adjust_modules(beacon)
        --game.print("cryogenic plant built with promethium science")
    end
end


function on_removed_entity(event)
    local entity = event.entity
    if (entity.name == "cryogenic-plant" and entity.get_recipe() and entity.get_recipe().name == "promethium-science-pack") and string.find(entity.surface.name, "platform-") then
        remove_beacon(entity)
    end
end


-- On a recipe change
local open_guis = {}
local close_guis = {}

function recipe_on_open(event)
    local entity = event.entity
    if entity and (entity.name == "cryogenic-plant") then
        -- Defining the open recipe
        if event.gui_type == defines.gui_type.entity and entity then
            local open_recipe_name = (entity.get_recipe() and entity.get_recipe().name) or "nil"
            open_guis[event.player_index] = {
                entity = entity,
                recipe = open_recipe_name
            }
        end
    end
end


function recipe_on_close(event)
    local entity = event.entity
    if entity and (entity.name == "cryogenic-plant") then
        -- Defining the closing recipe
        if event.gui_type == defines.gui_type.entity and entity then
            local close_recipe_name = (entity.get_recipe() and entity.get_recipe().name) or "nil"
            close_guis[event.player_index] = {
                entity = entity,
                recipe = close_recipe_name
            }
        end

        local open_recipe_name = open_guis[event.player_index].recipe
        local close_recipe_name = close_guis[event.player_index].recipe
        if open_recipe_name == close_recipe_name then -- No change, do nothing
        elseif (open_recipe_name == "nil") and close_recipe_name then -- create beacon if needed
            --game.print("Blank recipe changed to something else") 
            if close_recipe_name == "promethium-science-pack" then
                --Blank changed to a valid recipe, make a beacon
                --game.print("        Created a new beacon")
                beacon = create_beacon(entity)
                adjust_modules(beacon)
            end
        elseif open_recipe_name and (close_recipe_name == "nil") then -- remove beacon if needed
            if open_recipe_name == "promethium-science-pack" then
                --Valid recipe changed to blank, remove a beacon
                --game.print("        Removed a beacon")
                remove_beacon(entity)
            end
        elseif open_recipe_name and close_recipe_name then -- create, remove, or adjust if needed
            --game.print("Recipes changed. Tweak Beacons if needed") 
            if open_recipe_name == "promethium-science-pack" then -- Starting recipe was valid. Adjust or remove a beacon if needed
                if close_recipe_name ~= "promethium-science-pack" then
                    remove_beacon(entity)
                end
            else -- Starting recipe was invalid. Create a beacon if needed
                if close_recipe_name == "promethium-science-pack" then
                    --Create a beacon
                    --game.print("        Created a new beacon")
                    beacon = create_beacon(entity)
                    adjust_modules(beacon)
                end
            end
        end
    end
end


function paste_recipe(event) -- gross if statements lmao
    if (event.source.name == "cryogenic-plant") and (event.destination.name == "cryogenic-plant") then
        if not event.source.get_recipe() then -- If pasting a blank recipe (remove beacons)
            --game.print("        Pasted a blank on to promethium: remove")
            remove_beacon(event.destination)
        else -- If pasting a real recipe 
            if event.source.get_recipe().name == "promethium-science-pack" then -- If the source is a prod recipe (add/change beacons)
                --game.print("        Pasted promethium onto something: create beacon (or nothing)")
                beacon = create_beacon(event.destination)
                adjust_modules(beacon)
            else -- source is not a prod recipe (remove beacons if applicable)
                --game.print("        Pasted non promethium on to promethium: remove")
                remove_beacon(event.destination)
            end
        end
    elseif event.source.name ~= "cryogenic-plant" and event.destination.name == "cryogenic-plant" then --if not event.source.get_recipe() then -- If pasting a blank recipe from anything onto a building
        --game.print("        Pasted a blank from anything non cryogenic plant on to promethium: remove")
        remove_beacon(event.destination)
    end
end


-- Functions for tweaking rework beacons
function create_beacon(entity)
    local beacons = entity.surface.find_entities_filtered { name = "rework-beacon", area = { { entity.position.x, entity.position.y }, { entity.position.x + 1, entity.position.y + 1 } } }
    local beacon = beacons[1] -- there *should* only be one beacon. If not, I goofed something. hence that shortcut

    if beacon == nil then -- If beacon no exist, make one there
        beacon = entity.surface.create_entity({
            name = "rework-beacon",
            position = { entity.position.x, entity.position.y },
            force = entity.force,
        })
        storage.platforms[entity.surface.name].beacon_cache[serialize_position(beacon.position)] = beacon
    end
    return beacon
end


-- Simply removes a beacon, and removes from the cache
function remove_beacon(entity)
    local surface_name = entity.surface.name
    local position_key = {}
    local cached_beacon = {}
    if storage.platforms[surface_name] then
        position_key = serialize_position(entity.position)
        cached_beacon = storage.platforms[surface_name].beacon_cache[position_key]
    end
    if cached_beacon ~= nil then
        for _, beacon in pairs(entity.surface.find_entities_filtered{name="rework-beacon", position = entity.position}) do
            beacon.destroy()
            beacon = nil
            storage.platforms[surface_name].beacon_cache[position_key] = nil
        end
    end
end



-- Function which calculates the real effect strength
function calculate_effect_strength(distance)
    local effect_strength = 0
    distance = math.abs(distance)
    local selected_formula = settings.global["formula"].value -- Fetch the current formula setting
    local count_function = distance_functions[selected_formula]
    if count_function then
        effect_strength = 100* (count_function(distance)) 
        return math.min(effect_strength, 32767)
    else
        return 0
    end
end



function adjust_modules(beacon)
    if beacon.surface.platform.distance then
        local platformDistance = (beacon.surface.platform.distance) * prototypes.space_connection["solar-system-edge-shattered-planet"].length
        if platformDistance < 500 then
            platformDistance = 0
        end

        local effect_strength = calculate_effect_strength(math.floor(platformDistance))
        local module_counts = extract_bits(effect_strength)
        local inventory = beacon.get_module_inventory()
        if beacon.valid then
            inventory.clear()
        else
            storage.platforms[beacon.surface.name].beacon_cache[serialize_position(beacon.position)] = nil
        end
        for i, bit in ipairs(module_counts) do
            if bit == 1 then
                assert(inventory.insert({name = string.format("invis-module-%02i", i), count = 1}), "something goofed")
            end
        end
    end
end




--------- Detecting pasting a building onto another
--If you're reading this like "why only have annotations here?" it's cause I just learned about what they do at this point in development lol
---@param corner1 number[] The first corner as a table {x, y}.
---@param corner2 number[] The second corner as a table {x, y}.
---@return table The center of the two corners as a table with `x` and `y` fields.
function get_center_of_coordinates(corner1, corner2)
    local x = corner1.x + (corner2.x - corner1.x) / 2
    local y = corner1.y + (corner2.y - corner1.y) / 2
    return { x = x, y = y }
end


---@class Entity
---@field name string # The name of the entity.
---@field position table<string, number> # The position of the entity as {x = number, y = number}.

---@param entities Entity[] # A list of entities, each with a `name` and `position` field.
---@return table<string, number> left_top # The top-left coordinate of the bounding box as {x = number, y = number}.
---@return table<string, number> right_bottom # The bottom-right coordinate of the bounding box as {x = number, y = number}.
function get_blueprint_bounding_box(entities)
    if entities == nil then -- Return nothing if just pasting tiles
        return
    end

    local collision_box = {}
    local left_top_x = entities[1].position.x
    local left_top_y = entities[1].position.y
    local right_bottom_x = entities[1].position.x
    local right_bottom_y = entities[1].position.y

    for _, entity in pairs(entities) do
        collision_box = prototypes.entity[entity.name].collision_box

        if entity.position.x + collision_box.left_top.x < left_top_x then
            left_top_x = entity.position.x + collision_box.left_top.x
        end
        if entity.position.x + collision_box.right_bottom.x > right_bottom_x then
            right_bottom_x = entity.position.x + collision_box.right_bottom.x
        end
        if entity.position.y + collision_box.left_top.y < left_top_y then
            left_top_y = entity.position.y + collision_box.left_top.y
        end
        if entity.position.y + collision_box.right_bottom.y > right_bottom_y then
            right_bottom_y = entity.position.y + collision_box.right_bottom.y
        end
    end

    local left_top = {x = left_top_x, y = left_top_y}
    local right_bottom = {x = right_bottom_x, y = right_bottom_y}
    return left_top, right_bottom
end


---@param mouse_pos table<string, number> # The position of the mouse click when the blueprint was pasted, e.g., {x = 10, y = 20}.
---@param center_pos table<string, number> # The position of the center of the original blueprint, e.g., {x = 5, y = 15}.
---@param direction number # The rotation of the entities placed. 0 = 0 degrees, 4 = 90 degrees, 8 = 180 degrees, and so on.
---@param entity Entity # A single entity provided by the on_pre_build event
---@return table<string, number> # The new position of the entity after being pasted, e.g., {x = 12, y = 22}.
function pasted_position(mouse_pos, center_pos, entity, direction)
    local name = entity.name
    local relative_x = math.ceil((entity.position.x - center_pos.x) * 10) / 10
    local relative_y = math.ceil((entity.position.y - center_pos.y) * 10) / 10
    
    while direction >= 4 do -- Rotate 90 degrees clockwise
        temp = relative_x
        relative_x = -relative_y
        relative_y = temp
        direction = direction - 4
    end
    while direction <= -4 do -- Rotate 90 degrees counterclockwise
        temp = relative_y
        relative_y = -relative_x
        relative_x = temp
        direction = direction + 4
    end

    -- Need to round positions depending on the entities selection box (so the centers are properly placed)
    local selection_box = prototypes.entity[name].selection_box
    local pasted_x = 0
    local pasted_y = 0
    if (selection_box.right_bottom.x % 1) == 0 then
        pasted_x = round(mouse_pos.x + relative_x)
    else
        pasted_x = math.floor(mouse_pos.x + relative_x) + selection_box.right_bottom.x % 1
    end
    if (selection_box.right_bottom.y % 1) == 0 then
        pasted_y = round(mouse_pos.y + relative_y)
    else
        pasted_y = math.floor(mouse_pos.y + relative_y) + selection_box.right_bottom.y % 1
    end

    return {x = pasted_x, y = pasted_y}
end


-- Fires on_pre_build
function on_pre_build(event)
    local player = game.players[event.player_index]
    local surface = player.surface
    local entities = {}
    local mouse_pos = event.position -- position of the MOUSE when placing the blueprint.
    local direction = event.direction

    if storage.platforms[surface.name] == nil then -- Do nothing if the surface is not cached
        return
    end

    if player.is_cursor_blueprint() then
        local cursor_stack = player.cursor_stack
        if cursor_stack.valid_for_read == false then
            return
        else
            entities = cursor_stack.get_blueprint_entities()
        end
        --game.print("Player is placing a blueprint (or here, we care about if placing a cryoplant with a recipe already)")
    else
        return
    end
    
    left_top, right_bottom = get_blueprint_bounding_box(entities)
    if left_top and right_bottom then -- Do nothing if nil (such as if the bluepint is only tiles)
        center_pos = get_center_of_coordinates(left_top, right_bottom)
    else 
        return 
    end

    local cryoplants = {} -- Checking if any cryoplants were pasted
    for _, entity in pairs(entities) do
        if entity.name == "cryogenic-plant" then
            table.insert(cryoplants,entity)
        end
    end

    if not next(cryoplants) then -- ending early if no cryoplants
        --game.print("no cryoplants pasted")
        return
    end

    -- Iterate through the pasted cryoplants and check if there is a beacon at it's position.
    for _, cryoplant in pairs(cryoplants) do
        local pasted_pos = pasted_position(mouse_pos, center_pos, cryoplant, direction)
        local existing_cryoplant = surface.find_entities_filtered{position = pasted_pos, name = "cryogenic-plant"}[1]
        
        if existing_cryoplant then
            if (existing_cryoplant.get_recipe().name == "promethium-science-pack") and (cryoplant.recipe == "promethium-science-pack") then
                -- do nothing
            elseif (existing_cryoplant.get_recipe().name == "promethium-science-pack") and (cryoplant.recipe ~= "promethium-science-pack") then
                -- remove beacon
                remove_beacon(existing_cryoplant)
            elseif (existing_cryoplant.get_recipe().name ~= "promethium-science-pack") and (cryoplant.recipe == "promethium-science-pack") then
                -- create beacon
                beacon = create_beacon(existing_cryoplant)
                adjust_modules(beacon)
            else -- (existing_cryoplant.get_recipe().name ~= "promethium-science-pack") and (cryoplant.recipe ~= "promethium-science-pack") then
                -- do nothing
            end
        end
    end
end





function on_runtime_mod_setting_changed()
    if settings.global["custom-formula"] then
        update_custom_formula()
    end
end

function on_init()
    establish_variables()
    update_custom_formula()
end

function on_load()
    update_custom_formula()
end


Control = {
    on_nth_tick = {
        [15] = on_nth_tick
    },
    on_init                                             = function() on_init() end,
    on_load                                             = function() on_load() end,
    events = {
        -- Caching platforms
        [defines.events.on_surface_created]             = cache_platform,
        [defines.events.on_surface_deleted]             = platform_deleted,
        -- Buliding Entities
        [defines.events.on_pre_build]                   = on_pre_build,
        [defines.events.on_built_entity]                = on_built_entity,
        [defines.events.on_space_platform_built_entity] = on_built_entity,
        [defines.events.on_entity_cloned]               = on_built_entity,
        [defines.events.script_raised_built]            = on_built_entity,
        [defines.events.script_raised_revive]           = on_built_entity,
        [defines.events.on_player_mined_entity]         = on_removed_entity,
        [defines.events.on_entity_died]                 = on_removed_entity,
        [defines.events.script_raised_destroy]          = on_removed_entity,
        -- Swapping GUIs
        [defines.events.on_gui_opened]                  = recipe_on_open,
        [defines.events.on_gui_closed]                  = recipe_on_close,
        -- Pasting Building Settings
        [defines.events.on_entity_settings_pasted]      = paste_recipe,
        -- Changing Mod Settings
        [defines.events.on_runtime_mod_setting_changed] = on_runtime_mod_setting_changed
    }
}

handler.add_lib(Control)