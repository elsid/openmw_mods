local core = require('openmw.core')
local self = require('openmw.self')
local changes = require('lua_api_probe.changes')
local common = require('lua_api_probe.common')

-- Attached by global.lua to an NPC it spawns; runs the actions of changes.npc on that NPC for menu cells.
return {
    eventHandlers = {
        probeNpcHelper = function(data)
            local action = changes.npc[data.name:sub(5)]
            local ok, value = false, 'unknown NPC action ' .. tostring(data.name)
            if action ~= nil then
                ok, value = pcall(action, self, data.data)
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
