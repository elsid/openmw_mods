local menu = require('openmw.menu')

local done = false

return {
    engineHandlers = {
        onFrame = function()
            if done then
                return
            end
            done = true
            print('CHECK: an endless loop with the instruction limit')
            local ok, result = pcall(function()
                while true do
                end
            end)
            print(string.format('OK: the instruction limit stopped the loop: %s %s', ok, result))
            menu.quit()
        end,
    },
}
