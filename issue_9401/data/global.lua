-- Benchmark scenario for https://gitlab.com/OpenMW/openmw/-/work_items/9401.
-- Uses only Lua API available in OpenMW 0.49 (revision 76) so the same scenario runs on every later version.
-- Phases are counted in frames, not time: warmup -> still -> turn -> quit.
-- Markers "issue_9401 phase=<name>" in openmw.log are used by run_benchmark.sh to attach profilers.

local core = require('openmw.core')
local util = require('openmw.util')
local world = require('openmw.world')

-- Per-run parameters (position, view, phases) written by run_benchmark.sh into the run's data-local directory.
local config = require('scripts.issue_9401_config')

-- Lower city of Old Ebonheart (TR_Mainland), market street in front of Emercius' Quality Wares,
-- cell (7, -19). x, y are the exterior destination of the shop's door; the street there is at z ~792.
-- The player hovers above the street (flying, invisible: see startup console commands in run_benchmark.sh), so
-- wandering NPCs neither bump into nor stop next to the player.
-- No rotation on teleport: 0.49 ignores it for the player. The player script orients the view with controls.
local position = util.vector3(config.x, config.y, config.z)

local phases = config.phases

local frame = 0
local phaseIndex = 0
local phaseEnd = 0

local function player()
    return world.players[1]
end

local function startPhase(index)
    phaseIndex = index
    local phase = phases[index]
    local p = player()
    print(
        string.format(
            'issue_9401 phase=%s frame=%d position=%s yaw=%.3f game_hour=%.2f',
            phase and phase.name or 'end',
            frame,
            tostring(p.position),
            p.rotation:getYaw(),
            core.getGameTime() / 3600 % 24
        )
    )
    if phase == nil then
        core.quit()
        return
    end
    phaseEnd = frame + phase.frames
    p:sendEvent('Issue9401Phase', { name = phase.name, frames = phase.frames })
end

local function onUpdate()
    frame = frame + 1
    if frame == 1 then
        player():teleport('', position)
        startPhase(1)
        return
    end
    if frame >= phaseEnd then
        startPhase(phaseIndex + 1)
    end
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
    },
}
