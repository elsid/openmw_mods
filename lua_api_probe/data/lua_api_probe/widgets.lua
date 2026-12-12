-- Every UI property and external value with values of every kind on one widget type:
-- each element is created with one property set, holds a child Text, lives for a frame, gets the next value of the
-- same property with update() and is destroyed. Run from a player or menu cell:
-- return require('lua_api_probe.widgets').run(probe, 'Flex')
local ui = require('openmw.ui')
local util = require('openmw.util')
local common = require('lua_api_probe.common')

local M = {}

local properties = {
    'align', 'alpha', 'anchor', 'arrange', 'autoSize', 'caption', 'color', 'cursor', 'gap', 'horizontal',
    'ignorePointerEvents', 'inheritAlpha', 'multiline', 'padding', 'pointer', 'position', 'propagateEvents',
    'readOnly', 'relativePosition', 'relativeSize', 'resource', 'size', 'text', 'textAlignH', 'textAlignV',
    'textColor', 'textShadow', 'textShadowColor', 'textSize', 'tileH', 'tileV', 'visible', 'wordWrap', 'wrap',
}

local externals = { 'grow', 'move', 'resize', 'stretch' }

local function makeValues()
    local nan = 0 / 0
    return {
        { 'true', true },
        { '0', 0 },
        { '-1', -1 },
        { 'huge', 1e30 },
        { 'nan', nan },
        { 'string', 'x' },
        { 'emptyString', '' },
        { 'longString', string.rep('x', 100000) },
        { 'vector2', util.vector2(10, 10) },
        { 'negativeVector2', util.vector2(-1e9, -1e9) },
        { 'nanVector2', util.vector2(nan, nan) },
        { 'vector3', util.vector3(1, 2, 3) },
        { 'color', util.color.rgba(1, 0, 0, 1) },
        { 'texture', ui.texture({ path = 'white' }) },
        { 'alignment', ui.ALIGNMENT.Center },
        { 'table', {} },
        { 'function', function() end },
    }
end

local function layout(widgetType, props, external)
    return {
        layer = 'Windows',
        type = ui.TYPE[widgetType],
        props = props,
        external = external,
        content = ui.content({
            { type = ui.TYPE.Text, props = { text = 'child' }, external = external },
        }),
    }
end

function M.run(probe, widgetType)
    local values = makeValues()
    local created = 0
    local errors = {}
    local function record(ok, err)
        if not ok then
            local message = common.oneLine(err):gsub('^%[string "[^"]*"%]:%d+: ', '')
            errors[message] = (errors[message] or 0) + 1
        end
    end
    -- The elements of one property are made in one frame, updated in the next and destroyed in the one after: in a
    -- player script creation and updates are deferred, so their errors go to the log, not to pcall.
    local function sweep(names, isExternal)
        for _, name in ipairs(names) do
            local elements = {}
            for i, value in ipairs(values) do
                local t = { [name] = value[2] }
                local ok, element = pcall(ui.create, isExternal and layout(widgetType, {}, t)
                    or layout(widgetType, t, nil))
                record(ok, element)
                if ok then
                    created = created + 1
                    elements[i] = element
                end
            end
            probe.frames(1)
            for i, element in pairs(elements) do
                local nextValue = values[i % #values + 1][2]
                record(pcall(function()
                    if isExternal then
                        element.layout.external = { [name] = nextValue }
                    else
                        element.layout.props[name] = nextValue
                    end
                    element:update()
                end))
            end
            probe.frames(1)
            for _, element in pairs(elements) do
                record(pcall(element.destroy, element))
            end
            probe.frames(1)
        end
    end
    sweep(properties, false)
    sweep(externals, true)
    probe.frames(5)
    local messages = {}
    for message, count in pairs(errors) do
        table.insert(messages, string.format('%d x %s', count, message))
    end
    table.sort(messages)
    for _, message in ipairs(messages) do
        probe.note(string.format('%s: %s', widgetType, message))
    end
    return string.format('%d elements, %d kinds of error', created, #messages)
end

return M
