-- Player side of the issue 7610 benchmark scenario: first person, input and vanity mode blocked, a fixed view
-- (config.yaw, config.pitch) re-applied after every teleport, so every run renders the same frames.

local camera = require('openmw.camera')
local self = require('openmw.self')
local types = require('openmw.types')

local config = require('scripts.issue_7610_config')

local switches = types.Player.CONTROL_SWITCH
local lastMode = nil

local function wrapAngle(angle)
    return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function lockControls()
    for _, switch in ipairs({ 'Controls', 'Fighting', 'Jumping', 'Looking', 'Magic', 'ViewMode', 'VanityMode' }) do
        types.Player.setControlSwitch(self, switches[switch], false)
    end
    if camera.getMode() ~= camera.MODE.FirstPerson then
        camera.setMode(camera.MODE.FirstPerson)
    end
end

local function onPhase(data)
    print(string.format('issue_7610 player phase=%s yaw=%.3f pitch=%.3f', data.name, self.rotation:getYaw(),
        self.rotation:getPitch()))
    lockControls()
end

local function onUpdate()
    local mode = camera.getMode()
    if mode ~= lastMode then
        lastMode = mode
        if mode == camera.MODE.Vanity then
            print('issue_7610 vanity_detected')
        end
    end
    -- Controls rotate the player by exactly these angles in one frame; zero once the view matches.
    self.controls.yawChange = wrapAngle(config.yaw - self.rotation:getYaw())
    self.controls.pitchChange = config.pitch - self.rotation:getPitch()
end

return {
    engineHandlers = {
        onActive = lockControls,
        onUpdate = onUpdate,
    },
    eventHandlers = {
        Issue7610Phase = onPhase,
    },
}
