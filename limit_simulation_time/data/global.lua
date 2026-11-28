local core = require('openmw.core')

local function limitSimulationTime()
    local endTime = core.getSimulationTime() + 30
    while core.getSimulationTime() < endTime do
        coroutine.yield()
    end
    core.quit()
end

local function makeCoroutineWithErrorReporting(fn)
    local fatalErr = nil
    local function coroutineImpl()
        local ok, err = pcall(fn)
        if ok then
            return
        end
        fatalErr = err
    end
    local co = coroutine.create(coroutineImpl)
    return function()
        if coroutine.status(co) ~= 'dead' and not core.isWorldPaused() then
            coroutine.resume(co)
            if fatalErr then
                error(fatalErr, 2)
            end
        end
    end
end

return {
    engineHandlers = {
        onUpdate = makeCoroutineWithErrorReporting(limitSimulationTime),
    },
}
