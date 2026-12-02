local directory = os and os.getenv and (os.getenv("TEMP") or os.getenv("TMP"))
local prefix = directory and (directory .. "/noita-reload-bridge-1-")
local player, ready_frame, run_id

local function track_player(entity)
    player = entity
    ready_frame = GameGetFrameNum() + 36
    run_id = tostring(os.time()) .. "-" .. tostring(entity) .. "-" .. tostring(ready_frame)
end

function OnWorldInitialized()
    player = nil
end

function OnPlayerSpawned(entity)
    if prefix then track_player(entity) end
end

local function request_id()
    local file = io.open(prefix .. "request", "r")
    if not file then return nil end
    local value = file:read(64)
    file:close()
    return value and value:match("^%d[%d%-]+$")
end

local function inventory_records(rows)
    for _, inventory in ipairs(EntityGetAllChildren(player) or {}) do
        if EntityGetName(inventory) == "inventory_quick" then
            local flask_slot, flask = math.huge, nil
            for _, item in ipairs(EntityGetAllChildren(inventory) or {}) do
                local comp = EntityGetFirstComponentIncludingDisabled(item, "ItemComponent")
                local slot = comp and ComponentGetValue2(comp, "inventory_slot")
                local ability = EntityGetFirstComponentIncludingDisabled(item, "AbilityComponent")
                local wand = ability and ComponentGetValue2(ability, "use_gun_script")
                if slot and (slot == 0 or slot == 1) and (wand or EntityHasTag(item, "wand")) then
                    for _, card in ipairs(EntityGetAllChildren(item) or {}) do
                        local action = EntityGetFirstComponentIncludingDisabled(card, "ItemActionComponent")
                        local id = action and ComponentGetValue2(action, "action_id")
                        if id and id:match("^[A-Z0-9_]+$") then
                            rows[#rows + 1] = "spell" .. (slot + 1) .. "\t" .. id
                        end
                    end
                elseif slot and slot >= 0 and slot < flask_slot and EntityHasTag(item, "potion") then
                    flask_slot, flask = slot, item
                end
            end
            local material = flask and CellFactory_GetName(GetMaterialInventoryMainMaterial(flask))
            if material and material:match("^[a-z0-9_]+$") then
                rows[#rows + 1] = "flask\t" .. material
            end
            return true
        end
    end
end

local function chest_records(rows)
    local x, y, width, height = GameGetCameraBounds()
    local radius = math.sqrt(width * width + height * height) / 2
    local nearby = EntityGetInRadiusWithTag(x + width / 2, y + height / 2, radius, "chest")
    for _, chest in ipairs(nearby or {}) do
        local cx, cy = EntityGetTransform(chest)
        if cx >= x and cx <= x + width and cy >= y and cy <= y + height and EntityGetRootEntity(chest) == chest then
            local info = EntityGetFirstComponentIncludingDisabled(chest, "UIInfoComponent")
            local name = info and ComponentGetValue2(info, "name")
            if name == "$item_chest_treasure" then
                rows[#rows + 1] = "chest\tnormal"
            elseif name == "$item_chest_treasure_super" then
                rows[#rows + 1] = "chest\tgreater"
            end
        end
    end
end

function OnWorldPostUpdate()
    if not prefix or not io or not io.open then return end
    local frame = GameGetFrameNum()
    if frame % 8 ~= 0 or GameIsIntroPlaying() then return end
    local request = request_id()
    if not request then return end
    if not player or not EntityGetIsAlive(player) then
        local current = (EntityGetWithTag("player_unit") or {})[1]
        if not current then return end
        track_player(current)
    end
    if frame < ready_frame then return end

    local header = table.concat({ request, run_id, frame }, "\t")
    local rows = { "NoitaReload\t" .. header }
    if not inventory_records(rows) then return end
    chest_records(rows)
    rows[#rows + 1] = "end\t" .. header
    local file = io.open(prefix .. "state", "w")
    if file then
        file:write(table.concat(rows, "\n"), "\n")
        file:close()
    end
end
