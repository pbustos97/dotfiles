--!nonstrict
-- Discovers one-shot sound files in XDG sound directories for the picker.

local M = {}

local EXTENSIONS = { ".mp3", ".ogg", ".oga", ".wav", ".flac" }

local ROOTS = {
    { path = "~/.local/share/sounds", depth = 2 },
    { path = "/usr/share/sounds/freedesktop/stereo", depth = 1 },
    { path = "/usr/share/sounds/ocean/stereo", depth = 1 },
}

local function hasAudioExtension(name)
    local lower = string.lower(name)
    for _, ext in ipairs(EXTENSIONS) do
        if string.sub(lower, -#ext) == ext then
            return true
        end
    end
    return false
end

local function scanDir(dir, depth, out, seen)
    if depth < 0 then
        return
    end
    local entries = noctalia.listDir(dir)
    if not entries then
        return
    end
    for _, name in ipairs(entries) do
        if name ~= "." and name ~= ".." then
            local path = dir .. "/" .. name
            local info = noctalia.fileInfo(path)
            if info then
                if info.isDir then
                    if depth > 0 then
                        scanDir(path, depth - 1, out, seen)
                    end
                elseif hasAudioExtension(name) and not seen[path] then
                    seen[path] = true
                    table.insert(out, path)
                end
            end
        end
    end
end

function M.list()
    local out = {}
    local seen = {}
    for _, root in ipairs(ROOTS) do
        local dir = noctalia.expandPath(root.path)
        scanDir(dir, root.depth, out, seen)
    end
    table.sort(out)
    return out
end

function M.label(path)
    local home = noctalia.expandPath("~")
    if string.sub(path, 1, #home) == home then
        return "~" .. string.sub(path, #home + 1)
    end
    return path
end

return M
