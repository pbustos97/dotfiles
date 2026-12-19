--!nonstrict
-- Persists the selected microphone in Noctalia's per-plugin data directory.

local M = {}

M.DEFAULT = "DiscordVirtualMic"
local FILE = "selection.json"

local function filePath()
    local dir = noctalia.pluginDataDir()
    if not dir then
        return nil
    end
    return dir .. "/" .. FILE
end

function M.load()
    local path = filePath()
    if path then
        local raw = noctalia.readFile(path)
        if raw then
            local parsed = noctalia.json.decode(raw)
            if type(parsed) == "table" and type(parsed.source) == "string" then
                return parsed.source
            end
        end
    end
    return M.DEFAULT
end

function M.save(source)
    local path = filePath()
    if path then
        noctalia.writeFile(path, noctalia.json.encode({ source = source }))
    end
end

return M
