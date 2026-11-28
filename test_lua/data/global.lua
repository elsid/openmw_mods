local function makeOnFrame()
    local fatalErr = nil
    local impl = function()
--        print('global onFrame start')
        while true do
--            print('global onFrame continue')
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
--        print('global onFrame')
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
--        print('global onUpdate start')
        while true do
--            print('global onUpdate continue')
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
--        print('global onUpdate')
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
