local common = require('lua_api_probe.common')

return {
    engineHandlers = {
        onContentFilesLoaded = function()
            if common.config.mode == 'surface' then
                common.dumpSurface('load')
            end
        end,
    },
}
