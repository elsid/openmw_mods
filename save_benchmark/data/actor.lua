local state = {}

return {
    engineHandlers = {
        onInit = function(data)
            state = data or {}
        end,
        onSave = function()
            return state
        end,
        onLoad = function(data)
            state = data or {}
        end,
    },
}
