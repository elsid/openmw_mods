local common = require('common')

local player = nil

local function startMoveAcrossExteriorWorld()
    player:sendEvent('startMoveAcrossExteriorWorld')
end

local function setPlayer(value)
    player = value
end

return {
    engineHandlers = {
        onUpdate = common.makeCoroutineWithErrorReporting(startMoveAcrossExteriorWorld),
        onPlayerAdded = setPlayer,
    },
}
