--!nonstrict
-- Event-driven controller: no update()/polling. State is seeded once at load
-- and refreshed by IPC events from the keybind, widget click or picker.

local audio = require("./lib/audio.luau")
local selection = require("./lib/selection.luau")

local data = selection.load()
local source = data.source or ""
local muteSound = data.mute_sound or ""
local unmuteSound = data.unmute_sound or ""
local originals = data.originals or {}

local busy = false
local pendingSource = nil
local transitionSource

local function save()
    selection.save({
        source = source,
        mute_sound = muteSound,
        unmute_sound = unmuteSound,
        originals = originals,
    })
end

local function publishStatus(src, muted, available)
    noctalia.state.set("status", {
        source = src,
        muted = muted,
        available = available,
    })
end

local function readAndPublish(src, captureOriginal, onDone)
    if src == "" then
        publishStatus("", false, false)
        if onDone then
            onDone()
        end
        return
    end
    audio.readMute(src, function(muted, ok)
        if src ~= source then
            return
        end
        if captureOriginal and ok and originals[src] == nil then
            originals[src] = { muted = muted }
            save()
        end
        publishStatus(src, muted, ok)
        if onDone then
            onDone()
        end
    end)
end

local function processPending()
    busy = false
    local nextSource = pendingSource
    pendingSource = nil
    if nextSource ~= nil and nextSource ~= source then
        transitionSource(nextSource)
    end
end

transitionSource = function(newSource)
    if newSource == source then
        return
    end
    busy = true
    local oldSource = source
    local oldRec = oldSource ~= "" and originals[oldSource] or nil

    local function switchNow()
        source = newSource
        save()
        readAndPublish(newSource, true, function()
            processPending()
        end)
    end

    if oldSource ~= "" and oldRec ~= nil then
        audio.setMute(oldSource, oldRec.muted, function(ok)
            if ok then
                originals[oldSource] = nil
                save()
            else
                noctalia.log("discord-mic: failed to restore " .. oldSource .. "; will retry on next load")
            end
            switchNow()
        end)
    else
        switchNow()
    end
end

-- Seed the shared state once on load and persist resolved defaults.
noctalia.state.set("selected_source", source)
noctalia.state.set("mute_sound", muteSound)
noctalia.state.set("unmute_sound", unmuteSound)
save()
readAndPublish(source, true, nil)

-- Recover original states left over from a crash, disable or prior selection.
local orphans = {}
for name, rec in pairs(originals) do
    if name ~= source then
        table.insert(orphans, { name = name, muted = rec.muted })
    end
end
for _, item in ipairs(orphans) do
    audio.setMute(item.name, item.muted, function(ok)
        if ok and source ~= item.name then
            originals[item.name] = nil
            save()
        end
    end)
end

noctalia.state.watch("selected_source", function(value)
    if type(value) ~= "string" or value == source then
        return
    end
    if busy then
        pendingSource = value
        return
    end
    transitionSource(value)
end)

noctalia.state.watch("mute_sound", function(value)
    if type(value) == "string" and value ~= muteSound then
        muteSound = value
        save()
    end
end)

noctalia.state.watch("unmute_sound", function(value)
    if type(value) == "string" and value ~= unmuteSound then
        unmuteSound = value
        save()
    end
end)

function onIpc(event, payload)
    if event == "toggle" then
        if source == "" or busy then
            return
        end
        busy = true
        local targetSource = source
        audio.toggle(targetSource, muteSound, unmuteSound, function(muted, ok)
            if targetSource ~= source then
                processPending()
                return
            end
            if ok then
                if originals[targetSource] == nil then
                    originals[targetSource] = { muted = not muted }
                    save()
                end
                publishStatus(targetSource, muted, true)
                processPending()
            else
                readAndPublish(targetSource, false, function()
                    processPending()
                end)
            end
        end)
    elseif event == "refresh" then
        if not busy then
            readAndPublish(source, true, nil)
        end
    elseif event == "select" then
        if type(payload) == "string" then
            noctalia.state.set("selected_source", payload)
        end
    elseif event == "mute_sound" then
        if type(payload) == "string" then
            noctalia.state.set("mute_sound", payload)
        end
    elseif event == "unmute_sound" then
        if type(payload) == "string" then
            noctalia.state.set("unmute_sound", payload)
        end
    end
end

function onExit(_signal, reason)
    if reason == "disable" or reason == "uninstall" or reason == "shutdown" then
        if source ~= "" and originals[source] ~= nil then
            local target = originals[source].muted and "1" or "0"
            noctalia.runAsync({ audio.PACTL, "set-source-mute", source, target })
        end
    end
end
