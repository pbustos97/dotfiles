--!nonstrict
-- Audio helpers for the Discord Mic plugin (PipeWire via the PulseAudio API).

local M = {}

M.PACTL = "/usr/bin/pactl"
M.PAPLAY = "/usr/bin/paplay"
M.SINK = "alsa_output.usb-Yamaha_Corporation_Steinberg_UR12-00.analog-stereo"

local function play(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    local full = noctalia.expandPath(path)
    if not noctalia.fileExists(full) then
        return false
    end
    return noctalia.runAsync({ M.PAPLAY, "--device=" .. M.SINK, full })
end

M.play = play

function M.readMute(source, cb)
    if source == "" then
        cb(false, false)
        return
    end
    noctalia.runAsync({ M.PACTL, "get-source-mute", source }, function(res)
        if res.exitCode ~= 0 then
            cb(false, false)
            return
        end
        local out = res.stdout or ""
        local muted = string.find(out, "Mute:%s*yes") ~= nil
        local unmuted = string.find(out, "Mute:%s*no") ~= nil
        cb(muted, muted or unmuted)
    end)
end

function M.setMute(source, muted, cb)
    if source == "" then
        if cb then
            cb(false)
        end
        return
    end
    noctalia.runAsync({ M.PACTL, "set-source-mute", source, muted and "1" or "0" }, function(res)
        if cb then
            cb(res.exitCode == 0)
        end
    end)
end

function M.toggle(source, muteSound, unmuteSound, onDone)
    if source == "" then
        onDone(nil, false)
        return
    end
    M.readMute(source, function(muted, ok)
        if not ok then
            onDone(nil, false)
            return
        end
        local target = not muted
        M.setMute(source, target, function(setOk)
            if not setOk then
                onDone(nil, false)
                return
            end
            play(target and muteSound or unmuteSound)
            onDone(target, true)
        end)
    end)
end

function M.listSources(cb)
    noctalia.runAsync({ M.PACTL, "list", "sources" }, function(res)
        if res.exitCode ~= 0 then
            cb({}, "pactl list sources failed")
            return
        end
        local list = {}
        local name = nil
        local desc = ""

        local function flush()
            if name ~= nil and name ~= "" then
                table.insert(list, { name = name, description = desc })
            end
        end

        for line in string.gmatch(res.stdout or "", "[^\n]+") do
            local n = string.match(line, "^%s*Name:%s*(.-)%s*$")
            if n then
                flush()
                name = n
                desc = ""
            else
                local d = string.match(line, "^%s*Description:%s*(.-)%s*$")
                if d then
                    desc = d
                end
            end
        end
        flush()
        cb(list, nil)
    end)
end

return M
