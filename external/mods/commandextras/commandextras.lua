-- commandextras.lua
-- Written by: Kokorz
-- Last Updated: 2 May 2026
-- Adds extra command lists to the pause menu from external .dat files.

local MODULE_DIR = 'external/mods/commandextras/'
local DEFAULT_FILES = {
    MODULE_DIR .. 'SYSTEM MECHANICS.dat',
}

commandextras = commandextras or {}
commandextras.registered = commandextras.registered or {}
commandextras.loadedFiles = commandextras.loadedFiles or {}

local function f_trim(s)
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function f_colorFromHex(h)
    if type(h) ~= 'string' then
        return {}
    end
    h = h:gsub('^#', '')
    if #h == 6 then
        h = h .. 'ff'
    end
    if #h ~= 8 then
        return {}
    end
    local r = tonumber(h:sub(1, 2), 16) or 255
    local g = tonumber(h:sub(3, 4), 16) or 255
    local b = tonumber(h:sub(5, 6), 16) or 255
    local a = tonumber(h:sub(7, 8), 16) or 255
    return {r = r, g = g, b = b, a = a}
end

local function f_sortedGlyphKeys(glyphs)
    local keys = {}
    if type(glyphs) ~= 'table' then
        return keys
    end
    for key in pairs(glyphs) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a, b)
        return string.len(a) > string.len(b)
    end)
    return keys
end

local function f_commandlistData(t, str, align, col)
    local t_insert = {}
    str = str .. '<#>'
    for m1, m2 in str:gmatch('(.-)<([^<>%s]+)>') do
        if m1 ~= '' then
            table.insert(t_insert, {glyph = false, text = m1, align = align, col = col})
        end
        m2 = m2:gsub('&lt;', '<'):gsub('&gt;', '>'):gsub('&amp;', '&')
        if not m2:match('^#[A-Za-z0-9]+$') and not m2:match('^/$') and not m2:match('^#$') then
            table.insert(t_insert, {glyph = true, text = m2, align = align, col = col})
        elseif m2:match('^#[A-Za-z0-9]+$') then
            col = f_colorFromHex(m2)
        elseif m2:match('^/$') then
            col = {}
        end
    end
    if align == -1 then
        for i = #t_insert, 1, -1 do
            table.insert(t, t_insert[i])
        end
    else
        for i = 1, #t_insert do
            table.insert(t, t_insert[i])
        end
    end
    return t, col
end

local function f_lineToCommandlistRow(line, glyphKeys, initialCol)
    local subt = {}
    local col = initialCol or {}
    for segment in tostring(line):gmatch('(\t*[^\t]+)') do
        local tabs = 0
        segment = segment:gsub('^(\t*)', function(prefix)
            tabs = string.len(prefix)
            return ''
        end)
        local align = 1
        if tabs == 1 then
            align = 0
        elseif tabs > 1 then
            align = -1
        end
        if type(glyphKeys) == 'table' then
            for _, key in ipairs(glyphKeys) do
                local s = segment
                segment = s:gsub('()' .. main.f_escapePattern(key), function(pos)
                    if pos > 1 and s:sub(pos - 1, pos - 1) == '<' then
                        return key
                    end
                    local escaped = key:gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;')
                    return '<' .. escaped .. '>'
                end)
            end
        end
        subt, col = f_commandlistData(subt, segment, align, col)
    end
    return subt, col
end

local function f_rowsToCommandlist(lines)
    local commandlist = {}
    local glyphKeyList = f_sortedGlyphKeys(motif and motif.glyphs)
    local col = {}
    for _, rawLine in ipairs(lines) do
        if type(rawLine) ~= 'string' or rawLine == '' then
            table.insert(commandlist, {})
            col = {}
        else
            local row
            row, col = f_lineToCommandlistRow(rawLine, glyphKeyList, col)
            table.insert(commandlist, row)
        end
    end
    return commandlist
end

local function f_commandlistFromLines(name, lines)
    return {
        pn = 0,
        name = name,
        tbl = {movelistLine = 1},
        commandlist = f_rowsToCommandlist(lines),
    }
end

local function f_isCommandlistRows(v)
    return type(v) == 'table' and type(v[1]) == 'table' and type(v[1][1]) == 'table' and v[1][1].glyph ~= nil
end

local function f_storeEntry(name, data)
    if type(name) ~= 'string' or name == '' or type(data) ~= 'table' then
        return false
    end
    local entry = {
        name = name,
        commandlist = f_isCommandlistRows(data) and data or f_commandlistFromLines(name, data).commandlist,
    }
    for i, existing in ipairs(commandextras.registered) do
        if existing.name == name then
            commandextras.registered[i] = entry
            return true
        end
    end
    table.insert(commandextras.registered, entry)
    return true
end

function commandextras.register(name, data)
    return f_storeEntry(name, data)
end

function commandextras.registerFile(path, fallbackName)
    if type(path) ~= 'string' or path == '' then
        return false
    end
    if commandextras.loadedFiles[path] then
        return true
    end
    local content = main.f_fileRead(path, 'r', true)
    if content == nil or content == '' then
        return false
    end
    commandextras.loadedFiles[path] = true
    local currentName = fallbackName or path:match('([^/\\]+)%.dat$') or 'System'
    local currentRows = {}
    local glyphKeyList = f_sortedGlyphKeys(motif and motif.glyphs)
    local function flush()
        if #currentRows > 0 then
            f_storeEntry(currentName, currentRows)
            currentRows = {}
        end
    end
    for rawLine in (content .. '\n'):gmatch('(.-)\r?\n') do
        local line = rawLine:gsub('%s+$', '')
		local trimmed = f_trim(line)
		if trimmed == '' then
            if #currentRows > 0 then
                table.insert(currentRows, '')
            end
        elseif trimmed:match('^[;#]') or trimmed:match('^%-%-') then
            -- comment
        else
            local header = trimmed:match('^%[(.+)%]$')
            if header ~= nil then
                flush()
                currentName = f_trim(header)
            else
                table.insert(currentRows, line)
            end
        end
    end
    flush()
    return true
end

function commandextras.reload()
    commandextras.registered = {}
    commandextras.loadedFiles = {}
    for _, path in ipairs(DEFAULT_FILES) do
        commandextras.registerFile(path)
    end
end

local f_orig = menu.f_commandlistParse
function menu.f_commandlistParse()
    if type(f_orig) == 'function' then
        f_orig()
    else
        menu.t_movelists = menu.t_movelists or {}
    end
    for _, entry in ipairs(commandextras.registered) do
        table.insert(menu.t_movelists, {
            pn = 0,
            name = entry.name,
            tbl = {movelistLine = 1},
            commandlist = entry.commandlist,
        })
    end
end

commandextras.reload()

return commandextras
