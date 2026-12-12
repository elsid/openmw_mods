local core = require('openmw.core')
local self = require('openmw.self')
local changes = require('lua_api_probe.changes')
local common = require('lua_api_probe.common')

-- Functions changes.npc may set to run in engine handlers of this script.
local hooks = {}

-- Attached by global.lua to an NPC it spawns; runs the actions of changes.npc on that NPC for menu cells.
return {
    engineHandlers = {
        onSave = function()
            if hooks.onSave ~= nil then
                return hooks.onSave()
            end
        end,
        onLoad = function(data)
            hooks.loaded = data
        end,
    },
    eventHandlers = {
        probeNpcHelper = function(data)
            local action = changes.npc[data.name:sub(5)]
            local ok, value = false, 'unknown NPC action ' .. tostring(data.name)
            if action ~= nil then
                ok, value = pcall(action, self, data.data, hooks)
            end
            local result = { token = data.token }
            if ok then
                result.value = value
            else
                result.error = common.oneLine(value)
            end
            core.sendGlobalEvent('probePlayerHelperDone', result)
        end,
    },
}
