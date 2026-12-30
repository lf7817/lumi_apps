local Board = {}

function Board.empty(count)
    local out = {}
    for index = 1, count do
        out[index] = 0
    end
    return out
end

function Board.clone(source, count)
    local out = {}
    for index = 1, count do
        out[index] = source[index] or 0
    end
    return out
end

function Board.has_target(grid, count, target)
    for index = 1, count do
        if (grid[index] or 0) >= target then
            return true
        end
    end
    return false
end

function Board.max_tile(grid, count)
    local highest = 0
    for index = 1, count do
        local value = grid[index] or 0
        if value > highest then
            highest = value
        end
    end
    return highest
end

function Board.can_move(grid, size)
    for index = 1, size * size do
        if (grid[index] or 0) == 0 then
            return true
        end
    end
    for row = 0, size - 1 do
        for column = 0, size - 1 do
            local index = row * size + column + 1
            local value = grid[index]
            if column < size - 1 and value == grid[index + 1] then
                return true
            end
            if row < size - 1 and value == grid[index + size] then
                return true
            end
        end
    end
    return false
end

function Board.merge_line(values)
    local packed = {}
    for index = 1, #values do
        if values[index] ~= 0 then
            packed[#packed + 1] = values[index]
        end
    end
    local out = {}
    local gain = 0
    local index = 1
    while index <= #packed do
        if index < #packed and packed[index] == packed[index + 1] then
            local merged = packed[index] * 2
            out[#out + 1] = merged
            gain = gain + merged
            index = index + 2
        else
            out[#out + 1] = packed[index]
            index = index + 1
        end
    end
    while #out < #values do
        out[#out + 1] = 0
    end
    return out, gain
end

function Board.line_indices(direction, line, size)
    local indices = {}
    if direction == "left" then
        for column = 0, size - 1 do
            indices[#indices + 1] = line * size + column + 1
        end
    elseif direction == "right" then
        for column = size - 1, 0, -1 do
            indices[#indices + 1] = line * size + column + 1
        end
    elseif direction == "up" then
        for row = 0, size - 1 do
            indices[#indices + 1] = row * size + line + 1
        end
    else
        for row = size - 1, 0, -1 do
            indices[#indices + 1] = row * size + line + 1
        end
    end
    return indices
end

return Board
