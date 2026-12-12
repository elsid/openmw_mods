local common = require('lua_api_probe.common')

return {
    engineHandlers = {
        onContentFilesLoaded = function()
            if common.config.mode == 'surface' then
                common.dumpSurface('load')
            elseif common.config.mode == 'cells' then
                for _, cell in ipairs(common.config.cells) do
                    if cell.context == 'load' then
                        common.runCell(cell, { context = 'load' })
                    end
                end
            end
        end,
    },
}
