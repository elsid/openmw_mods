-- Player side of the issue 9401 benchmark scenario: keep the camera fixed in first person, block input and
-- vanity mode, orient the view, and turn during a "turn" phase. Only Lua API available in OpenMW 0.49.
-- Per-run parameters come from scripts/issue_9401_config.lua written by run_benchmark.sh.

local camera = require('openmw.camera')
local self = require('openmw.self')
local types = require('openmw.types')

local config = require('scripts.issue_9401_config')

local switches = types.Player.CONTROL_SWITCH
local yawPerFrame = 0
local orient = false
local frame = 0
local turnFrame = 0
local lastMode = nil
local phase = nil
local viewChangedReported = false

local function wrapAngle(angle)
    return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function lockControls()
    types.Player.setControlSwitch(self, switches.Controls, false)
    types.Player.setControlSwitch(self, switches.Fighting, false)
    types.Player.setControlSwitch(self, switches.Jumping, false)
    types.Player.setControlSwitch(self, switches.Looking, false)
    types.Player.setControlSwitch(self, switches.Magic, false)
    types.Player.setControlSwitch(self, switches.ViewMode, false)
    types.Player.setControlSwitch(self, switches.VanityMode, false)
    -- Only when needed: on 0.49 camera.setMode(FirstPerson) while already in first person resets the view to the
    -- player's original yaw (smoke run 5: yaw snapped from -1.571 to 0 at the start of the still phase).
    if camera.getMode() ~= camera.MODE.FirstPerson then
        camera.setMode(camera.MODE.FirstPerson)
    end
end

local function describe(prefix)
    local effects = types.Actor.activeEffects(self)
    print(
        string.format(
            'issue_9401 %s frame=%d camera_mode=%s player_yaw=%.3f camera_yaw=%.3f player_pitch=%.3f camera_pitch=%.3f'
                .. ' z=%.1f levitate=%s invisible=%s vanity_switch=%s',
            prefix,
            frame,
            tostring(camera.getMode()),
            self.rotation:getYaw(),
            camera.getYaw(),
            self.rotation:getPitch(),
            camera.getPitch(),
            self.position.z,
            tostring(effects:getEffect('levitate').magnitude),
            tostring(effects:getEffect('invisibility').magnitude),
            tostring(types.Player.getControlSwitch(self, switches.VanityMode))
        )
    )
end

local function onPhase(data)
    describe('player phase=' .. data.name)
    phase = data.name
    if data.name == 'turn' then
        yawPerFrame = 2 * math.pi / data.frames
    else
        yawPerFrame = 0
    end
    if data.name == 'warmup' then
        -- Controls are locked once here (and in onActive), never again after the view is oriented.
        lockControls()
        orient = true
    end
end

local function onUpdate()
    frame = frame + 1
    -- Any camera mode change is logged when it happens. Vanity (3) orbits the player and changes what is rendered:
    -- such a run is invalid, run_benchmark.sh rejects runs with the vanity_detected marker.
    local mode = camera.getMode()
    if mode ~= lastMode then
        describe('camera_mode_change from=' .. tostring(lastMode))
        lastMode = mode
        if mode == camera.MODE.Vanity then
            print('issue_9401 vanity_detected')
        end
    end
    if frame % 100 == 0 then
        describe('track')
    end
    -- The still phase must keep exactly the configured view; any change makes the run invalid.
    if phase == 'still' and not viewChangedReported then
        local yawError = math.abs(wrapAngle(camera.getYaw() - config.yaw))
        local pitchError = math.abs(camera.getPitch() - config.pitch)
        if yawError > 0.01 or pitchError > 0.01 then
            viewChangedReported = true
            describe('view_changed')
        end
    end
    if orient then
        -- One frame of yaw/pitch change: controls rotate the player by exactly this many radians.
        orient = false
        self.controls.yawChange = wrapAngle(config.yaw - self.rotation:getYaw())
        self.controls.pitchChange = config.pitch - self.rotation:getPitch()
    elseif yawPerFrame ~= 0 then
        self.controls.yawChange = yawPerFrame
        turnFrame = turnFrame + 1
        if turnFrame % 450 == 0 then
            describe('turn')
        end
    else
        self.controls.yawChange = 0
        self.controls.pitchChange = 0
    end
end

return {
    engineHandlers = {
        onActive = lockControls,
        onUpdate = onUpdate,
    },
    eventHandlers = {
        Issue9401Phase = onPhase,
    },
}
