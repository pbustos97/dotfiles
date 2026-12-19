--!nonstrict
-- Persists source, mute/unmute sounds and original mute states in
-- Noctalia's per-plugin data directory.

local M = {}

M.DEFAULT_SOURCE = "DiscordVirtualMic"
M.DEFAULT_MUTE_SOUND = "~/.local/share/sounds/discord-mute-sound.mp3"
M.DEFAULT_UNMUTE_SOUND = "~/.local/share/sounds/discord-unmute-sound.mp3"

local FILE = "selection.json"

local function filePath()
    local dir = noctalia.pluginDataDir()
    if not dir then
        return nil
    end
    return dir .. "/" .. FILE
end

local function defaultSound(path)
    if path == "" then
        return ""
    end
    local full = noctalia.expandPath(path)
    if noctalia.fileExists(full) then
        return full
    end
    return ""
end

function M.defaults()
    return {
        version = 1,
        source = M.DEFAULT_SOURCE,
        mute_sound = defaultSound(M.DEFAULT_MUTE_SOUND),
        unmute_sound = defaultSound(M.DEFAULT_UNMUTE_SOUND),
        originals = {},
    }
end

function M.load()
    local state = M.defaults()
    local path = filePath()
    if not path then
        return state
    end
    local raw = noctalia.readFile(path)
    if not raw then
        return state
    end
    local parsed = noctalia.json.decode(raw)
    if type(parsed) ~= "table" then
        return state
    end
    if type(parsed.source) == "string" then
        state.source = parsed.source
    end
    if type(parsed.mute_sound) == "string" then
        state.mute_sound = parsed.mute_sound
    end
    if type(parsed.unmute_sound) == "string" then
        state.unmute_sound = parsed.unmute_sound
    end
    if type(parsed.originals) == "table" then
        state.originals = {}
        for name, rec in pairs(parsed.originals) do
            if type(name) == "string" and type(rec) == "table" and type(rec.muted) == "boolean" then
                state.originals[name] = { muted = rec.muted }
            end
        end
    end
    state.version = 1
    return state
end

function M.save(state)
    local path = filePath()
    if not path then
        return false
    end
    local originals = {}
    for name, rec in pairs(state.originals or {}) do
        if type(name) == "string" and type(rec) == "table" and type(rec.muted) == "boolean" then
            originals[name] = { muted = rec.muted }
        end
    end
    local data = {
        version = 1,
        source = state.source or "",
        mute_sound = state.mute_sound or "",
        unmute_sound = state.unmute_sound or "",
        originals = originals,
    }
    local ok = noctalia.writeFile(path, noctalia.json.encode(data))
    return ok and true or false
end

return M
