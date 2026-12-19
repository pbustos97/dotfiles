--!nonstrict
-- Settings/picker panel: choose the controlled microphone plus mute/unmute
-- sounds (or no sound). Selections are saved by the controller.

local audio = require("./lib/audio.luau")
local selection = require("./lib/selection.luau")
local sounds = require("./lib/sounds.luau")

local isOpen = false
local loading = false
local loadError = nil
local sources = {}
local soundFiles = {}
local selected = ""
local muteSound = ""
local unmuteSound = ""

local function currentSource()
    local s = noctalia.state.get("selected_source")
    if type(s) == "string" then
        return s
    end
    return selection.load().source or ""
end

local function currentSound(key)
    local v = noctalia.state.get(key)
    if type(v) == "string" then
        return v
    end
    local saved = selection.load()
    return saved[key] or ""
end

local function syncFromState()
    selected = currentSource()
    muteSound = currentSound("mute_sound")
    unmuteSound = currentSound("unmute_sound")
end

local function sourceLabel(item)
    if item.description ~= "" and item.description ~= item.name then
        return item.description .. " (" .. item.name .. ")"
    end
    return item.name
end

local function buildSourceOptions()
    local options = { "None (stop controlling)" }
    local names = { "" }
    local seen = {}

    local function add(item)
        if not item or seen[item.name] then
            return
        end
        seen[item.name] = true
        table.insert(names, item.name)
        table.insert(options, sourceLabel(item))
    end

    for _, item in ipairs(sources) do
        if not string.match(item.name, "%.monitor$") or item.name == selected then
            add(item)
        end
    end
    if selected ~= "" and not seen[selected] then
        add({ name = selected, description = selected .. " (not currently available)" })
    end

    local selectedIndex = 0
    for i, name in ipairs(names) do
        if name == selected then
            selectedIndex = i - 1
            break
        end
    end
    return options, names, selectedIndex
end

local function buildSoundOptions(current)
    local options = { "None (no sound)" }
    local paths = { "" }
    local seen = false

    for _, path in ipairs(soundFiles) do
        if path == current then
            seen = true
        end
        table.insert(paths, path)
        table.insert(options, sounds.label(path))
    end
    if current ~= "" and not seen then
        table.insert(paths, current)
        table.insert(options, "Missing: " .. sounds.label(current) .. " (no sound)")
    end

    local selectedIndex = 0
    for i, path in ipairs(paths) do
        if path == current then
            selectedIndex = i - 1
            break
        end
    end
    return options, paths, selectedIndex
end

local function soundStateText(current)
    if current == "" then
        return "No sound selected."
    end
    if not noctalia.fileExists(noctalia.expandPath(current)) then
        return "File not found — toggles will be silent."
    end
    return "Selected: " .. sounds.label(current)
end

local function canPreview(path)
    return type(path) == "string" and path ~= "" and noctalia.fileExists(noctalia.expandPath(path))
end

local function soundControl(options, selectedIndex, onChange, previewText, previewHandler, currentPath)
    local select = ui.select({
        options = options,
        selectedIndex = selectedIndex,
        enabled = not loading,
        flexGrow = 1,
        onChange = onChange,
    })
    if not canPreview(currentPath) then
        return select
    end
    return ui.row({ gap = 8, align = "center" }, {
        select,
        ui.button({ glyph = "player-play", tooltip = previewText, onClick = previewHandler }),
    })
end

local function render()
    if not isOpen then
        return
    end
    local sourceOptions, _, sourceIndex = buildSourceOptions()
    local muteOptions, _, muteIndex = buildSoundOptions(muteSound)
    local unmuteOptions, _, unmuteIndex = buildSoundOptions(unmuteSound)

    local statusLabel = "State: no microphone selected"
    local st = noctalia.state.get("status")
    if selected ~= "" then
        if type(st) == "table" and st.source == selected then
            if not st.available then
                statusLabel = "State: unavailable"
            elseif st.muted then
                statusLabel = "State: muted"
            else
                statusLabel = "State: live"
            end
        else
            statusLabel = "State: unknown"
        end
    end

    local children = {
        ui.label({ text = "Discord Mic", fontSize = 16, fontWeight = "bold", color = "on_surface" }),
        ui.label({ text = "Microphone", fontWeight = "medium", color = "on_surface_variant" }),
        ui.label({ text = "Current: " .. (selected == "" and "None" or selected), color = "on_surface_variant" }),
    }
    if loadError then
        table.insert(children, ui.label({ text = loadError, color = "error" }))
    end
    table.insert(children, ui.select({
        options = sourceOptions,
        selectedIndex = sourceIndex,
        enabled = not loading,
        onChange = "onSelectSource",
    }))
    table.insert(children, ui.label({ text = statusLabel, color = "on_surface_variant" }))
    table.insert(children, ui.label({ text = "Mute sound", fontWeight = "medium", color = "on_surface_variant" }))
    table.insert(children, soundControl(
        muteOptions, muteIndex, "onSelectMuteSound",
        "Preview mute sound", "onPreviewMuteSound", muteSound
    ))
    table.insert(children, ui.label({ text = soundStateText(muteSound), color = "on_surface_variant" }))
    table.insert(children, ui.label({ text = "Unmute sound", fontWeight = "medium", color = "on_surface_variant" }))
    table.insert(children, soundControl(
        unmuteOptions, unmuteIndex, "onSelectUnmuteSound",
        "Preview unmute sound", "onPreviewUnmuteSound", unmuteSound
    ))
    table.insert(children, ui.label({ text = soundStateText(unmuteSound), color = "on_surface_variant" }))
    table.insert(children, ui.row({ gap = 8, align = "center" }, {
        ui.button({ text = "Refresh", glyph = "refresh", onClick = "onRefresh" }),
        ui.button({ text = "Close", variant = "secondary", onClick = "closePanel" }),
    }))
    if loading then
        table.insert(children, ui.label({ text = "Loading sources…", color = "on_surface_variant" }))
    end
    panel.render(ui.column({ flexGrow = 1, gap = 10, padding = 16 }, children))
end

local function loadSources()
    loading = true
    loadError = nil
    render()
    audio.listSources(function(list, err)
        loading = false
        if err then
            loadError = err
            sources = {}
        else
            sources = list or {}
        end
        render()
    end)
end

function onOpen(_context)
    isOpen = true
    syncFromState()
    soundFiles = sounds.list()
    loadSources()
end

function onClose()
    isOpen = false
end

function onRefresh()
    syncFromState()
    soundFiles = sounds.list()
    loadSources()
end

function onSelectSource(indexText)
    local idx = tonumber(indexText) or 0
    local _, names = buildSourceOptions()
    local chosen = names[idx + 1]
    if chosen == nil then
        return
    end
    selected = chosen
    noctalia.state.set("selected_source", chosen)
    render()
end

function onSelectMuteSound(indexText)
    local idx = tonumber(indexText) or 0
    local _, paths = buildSoundOptions(muteSound)
    local chosen = paths[idx + 1]
    if chosen == nil then
        return
    end
    muteSound = chosen
    noctalia.state.set("mute_sound", chosen)
    render()
end

function onSelectUnmuteSound(indexText)
    local idx = tonumber(indexText) or 0
    local _, paths = buildSoundOptions(unmuteSound)
    local chosen = paths[idx + 1]
    if chosen == nil then
        return
    end
    unmuteSound = chosen
    noctalia.state.set("unmute_sound", chosen)
    render()
end

function closePanel()
    panel.close()
end

function onPreviewMuteSound()
    if canPreview(muteSound) then
        audio.play(muteSound)
    end
end

function onPreviewUnmuteSound()
    if canPreview(unmuteSound) then
        audio.play(unmuteSound)
    end
end

noctalia.state.watch("status", function()
    render()
end)
