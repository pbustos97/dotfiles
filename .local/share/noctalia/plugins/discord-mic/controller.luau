--!nonstrict
-- Event-driven controller: no update()/polling. State is seeded once at load
-- and refreshed by IPC events from the keybind, widget click or mic picker.

local audio = require("./lib/audio.luau")
local selection = require("./lib/selection.luau")

local source = selection.load()
local busy = false

local function publish(src, muted, available)
    noctalia.state.set("status", {
        source = src,
        muted = muted,
        available = available,
    })
end

local function refresh(src)
    if src == "" then
        publish("", false, false)
        return
    end
    audio.readMute(src, function(muted, ok)
        if src ~= source then
            return
        end
        publish(src, muted, ok)
    end)
end

-- Seed the shared state once on load.
noctalia.state.set("selected_source", source)
refresh(source)

noctalia.state.watch("selected_source", function(value)
    if type(value) ~= "string" or value == source then
        return
    end
    source = value
    selection.save(source)
    refresh(source)
end)

function onIpc(event, payload)
    if event == "toggle" then
        if source == "" or busy then
            return
        end
        busy = true
        local targetSource = source
        audio.toggle(targetSource, function(muted, ok)
            busy = false
            if targetSource ~= source then
                return
            end
            if ok then
                publish(targetSource, muted, true)
            else
                refresh(targetSource)
            end
        end)
    elseif event == "refresh" then
        refresh(source)
    elseif event == "select" then
        if type(payload) == "string" then
            noctalia.state.set("selected_source", payload)
        end
    end
end
