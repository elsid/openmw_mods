local AI = require('openmw.interfaces').AI

return {
    engineHandlers = {
        onInit = function(data)
            AI.startPackage({ type = 'Travel', destPosition = data.destination })
        end,
    },
}
