--!nonstrict
-- Bar indicator: renders the muted/live state published by the controller.
-- Click toggles the selected mic; right-click opens the microphone picker.

local lastStatus = nil

local function normalize(status)
    if type(status) ~= "table" then
        return { source = "", muted = false, available = false }
    end
    return status
end

local function render()
    local status = normalize(lastStatus)
    local source = status.source or ""
    if source == "" then
        barWidget.setGlyph("microphone-off")
        barWidget.setGlyphColor("outline_variant")
        barWidget.setText("")
        barWidget.setTooltip("No microphone selected — right-click to choose")
    elseif not status.available then
        barWidget.setGlyph("microphone-off")
        barWidget.setGlyphColor("outline_variant")
        barWidget.setText("")
        barWidget.setTooltip("Unavailable: " .. source .. " — right-click to choose")
    elseif status.muted then
        barWidget.setGlyph("microphone-off")
        barWidget.setGlyphColor("error")
        barWidget.setText("")
        barWidget.setTooltip("Muted: " .. source .. " — right-click to choose")
    else
        barWidget.setGlyph("microphone")
        barWidget.setGlyphColor("primary")
        barWidget.setText("")
        barWidget.setTooltip("Live: " .. source .. " — right-click to choose")
    end
end

lastStatus = noctalia.state.get("status")
render()

noctalia.state.watch("status", function(value)
    lastStatus = value
    render()
end)

function onClick()
    local status = normalize(lastStatus)
    if (status.source or "") == "" then
        noctalia.togglePanel("daniel/discord-mic:picker")
        return
    end
    noctalia.runAsync({
        "/usr/bin/noctalia",
        "msg",
        "plugin",
        "daniel/discord-mic:controller",
        "all",
        "toggle",
    })
end

function onRightClick()
    noctalia.togglePanel("daniel/discord-mic:picker")
end
