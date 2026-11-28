local self = require('openmw.self')
local util = require('openmw.util')
local core = require('openmw.core')
local types = require('openmw.types')
local nearby = require('openmw.nearby')
local camera = require('openmw.camera')

local function makeCoroutine(fn)
    local co = coroutine.create(fn)
    return function()
        if coroutine.status(co) ~= 'dead' and not core.isWorldPaused() then
            coroutine.resume(co)
        end
    end
end

return {
    engineHandlers = {
        onFrame = makeCoroutine(function()
            camera.setMode(camera.MODE.FirstPerson)

            local options = {
                agentBounds = types.Actor.getPathfindingAgentBounds(self),
            }
            local nextTime = 0
            local use = self.ATTACK_TYPE.NoAttack

            local attributes = {}
            for k, v in pairs(types.Actor.stats.attributes) do
                attributes[k] = v(self).base
            end

            types.Actor.stats.attributes.speed(self).base = 100
            types.Actor.stats.attributes.strength(self).base = 1000
            types.Actor.stats.attributes.agility(self).base = 1000

            local weaponId = 'basic_dagger1h'
            local weapon

            while true do
                weapon = types.Actor.inventory(self):find(weaponId)
                if weapon ~= nil then
                    break
                end
                coroutine.yield()
            end

            types.Actor.setEquipment(self, {[types.Actor.EQUIPMENT_SLOT.CarriedRight] = weapon})

            coroutine.yield()

            types.Actor.setStance(self, types.Actor.STANCE.Weapon)

            local previousHealth = nil
            local targetActor = nil

            while true do
                local time = core.getSimulationTime()

                if targetActor ~= nil and types.Actor.stats.dynamic.health(targetActor).current < previousHealth then
                    local damage = previousHealth - types.Actor.stats.dynamic.health(targetActor).current
                    print('Dealt ' .. damage .. ' damage to ' .. tostring(targetActor))
                    -- break
                end

                if targetActor ~= nil then
                    print(string.format(
                        'player weapon attack time=%s distance=%s targetActor=%s previousHealth=%s currentHealth=%s',
                        time, targetActor, (targetActor.position - self.position):length(),
                        previousHealth, types.Actor.stats.dynamic.health(targetActor).current
                    ))
                else
                    print(string.format('player weapon attack time=%s', time))
                end

                local minDistance = nil
                for _, actor in ipairs(nearby.actors) do
                    if actor.id ~= self.id then
                        local distance = (actor.position - self.position):length()
                        if (minDistance == nil or minDistance > distance) and not types.Actor.isDead(actor) then
                            minDistance = distance
                            targetActor = actor
                        end
                    end
                end

                if targetActor == nil then
                    break
                end

                previousHealth = types.Actor.stats.dynamic.health(targetActor).current

                local destination
                if minDistance > 100 then
                    local _, path = nearby.findPath(self.position, targetActor.position, options)

                    destination = path[2]
                    use = self.ATTACK_TYPE.NoAttack

                    self.controls.run = true
                    self.controls.movement = 1
                else
                    local halfExtents = types.Actor.getPathfindingAgentBounds(targetActor).halfExtents
                    destination = targetActor.position - util.vector3(0, 0, halfExtents.z)

                    if nextTime < time then
                        if use == 0 then
                            use = self.ATTACK_TYPE.Any
                            nextTime = time + 0.5
                            print('player weapon attack attack', self.position, targetActor.position)
                        else
                            use = self.ATTACK_TYPE.NoAttack
                        end
                    end
                end
                self.controls.use = use

                local direction = destination - self.position
                direction = direction:normalize()
                local yaw = math.atan2(direction.x, direction.y)
                local pitch = math.asin(util.clamp(-direction.z, -1, 1))
                self.controls.yawChange = util.normalizeAngle(yaw - self.rotation:getYaw())
                self.controls.pitchChange = util.normalizeAngle(pitch - self.rotation:getPitch())

                coroutine.yield()
            end

            for k, v in pairs(types.Actor.stats.attributes) do
                v(self).base = attributes[k]
            end
        end),
    },
}
