local core = require('openmw.core') -- luacheck: ignore 211 (used by the commented-out code)
local self = require('openmw.self')
local types = require('openmw.types')

local function makeOnFrame()
    local fatalErr = nil
    local impl = function()
--        print('player onFrame start')

--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.Controls, false)
--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.Fighting, false)
--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.Jumping, false)
--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.Looking, false)
--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.Magic, false)
--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.VanityMode, false)
--        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH.ViewMode, false)

        local nextTime = 0 -- luacheck: ignore 211 (used by the commented-out code)
        local use = self.ATTACK_TYPE.NoAttack
        while true do
--            print('player onFrame continue')
            types.Actor.setStance(self, types.Actor.STANCE.Weapon)
--            local time = core.getSimulationTime()
--            if nextTime < time then
--                if use == self.ATTACK_TYPE.NoAttack then
--                    use = self.ATTACK_TYPE.Any
--                    nextTime = time + 0.5
--                else
--                    use = 0
--                end
--            end
            if use == self.ATTACK_TYPE.NoAttack then
                use = self.ATTACK_TYPE.Any
            else
                use = self.ATTACK_TYPE.NoAttack
            end
            self.controls.use = use
            coroutine.yield()
        end
    end
    local function coroutineImpl()
        local ok, err = pcall(impl)
        if ok then
            return
        end
        fatalErr = err
    end
    local co = coroutine.create(coroutineImpl)
    return function()
--        print('player onFrame')
        if coroutine.status(co) ~= 'dead' then
            coroutine.resume(co)
            if fatalErr then
                error(fatalErr, 2)
            end
        end
    end
end

local function makeOnUpdate()
    local fatalErr = nil
    local impl = function()
--        print('player onUpdate start')
        while true do
--            print('player onUpdate continue')
            coroutine.yield()
        end
    end
    local function coroutineImpl()
        local ok, err = pcall(impl)
        if ok then
            return
        end
        fatalErr = err
    end
    local co = coroutine.create(coroutineImpl)
    return function()
--        print('player onUpdate')
        if coroutine.status(co) ~= 'dead' then
            coroutine.resume(co)
            if fatalErr then
                error(fatalErr, 2)
            end
        end
    end
end

return {
    engineHandlers = {
        onFrame = makeOnFrame(),
        onUpdate = makeOnUpdate(),
    }
}
