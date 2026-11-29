-- Action Wheel geometry: a slice is chosen by the direction of the pointer, not by hitting a
-- small target (ACT-1, ACT-2). The ring is 8 units of 45 degrees. Angles are degrees, 0 = north
-- (up), increasing clockwise, in [0, 360).

local WheelLayout = {}

WheelLayout.UNITS = 8
WheelLayout.UNIT_DEGREES = 45

-- The first slice is centred on south so that Stop, which sits first and is the largest, is
-- straight down from the centre (CTL-3).
local SOUTH = 180

-- Returns one sector per slice, clockwise from the anchor, or nil and a reason. Units left
-- unused are a gap at the end where nothing is selected. `to` is exclusive and wraps past 360
-- to 0; `span` is the width in degrees.
function WheelLayout.sectors(slices)
    local total = 0
    for index = 1, #slices do
        local weight = slices[index].weight or 1
        if weight ~= 1 and weight ~= 2 then
            return nil, "weight"
        end
        total = total + weight
    end
    if total > WheelLayout.UNITS then
        return nil, "too_heavy"
    end

    local sectors = {}
    local firstWeight = slices[1] and slices[1].weight or 1
    local from = (SOUTH - firstWeight * WheelLayout.UNIT_DEGREES / 2) % 360
    for index = 1, #slices do
        local weight = slices[index].weight or 1
        local span = weight * WheelLayout.UNIT_DEGREES
        sectors[index] = {
            from = from,
            to = (from + span) % 360,
            centre = (from + span / 2) % 360,
            span = span,
            weight = weight,
        }
        from = (from + span) % 360
    end
    return sectors
end

-- Direction of a pointer offset from the wheel centre; dy is positive downwards.
function WheelLayout.angleOf(dx, dy)
    if dx == 0 and dy == 0 then
        return 0
    end
    local angle = math.deg(math.atan2(dx, -dy)) % 360
    if angle >= 360 then
        return 0
    end
    return angle
end

-- The slice the pointer selects, or nil. Inside the dead radius is the cancel zone. Beyond it
-- only the direction counts, at any distance, including outside the drawn ring (ACT-2).
function WheelLayout.sliceAt(dx, dy, slices, deadRadius)
    if dx * dx + dy * dy < deadRadius * deadRadius then
        return nil
    end
    local sectors = WheelLayout.sectors(slices)
    if sectors == nil then
        return nil
    end
    local angle = WheelLayout.angleOf(dx, dy)
    for index = 1, #sectors do
        if (angle - sectors[index].from) % 360 < sectors[index].span then
            return index
        end
    end
    return nil
end

-- One square tile per slice, centred `radius` from the wheel centre along the sector's centre
-- direction. A double-width slice gets a tile 1.5 times larger.
function WheelLayout.tiles(cx, cy, slices, radius, tileSize)
    local sectors, reason = WheelLayout.sectors(slices)
    if sectors == nil then
        return nil, reason
    end
    local tiles = {}
    for index = 1, #sectors do
        local radians = math.rad(sectors[index].centre)
        local size = sectors[index].weight == 2 and tileSize * 1.5 or tileSize
        local x = cx + radius * math.sin(radians)
        local y = cy - radius * math.cos(radians)
        tiles[index] = Taca.Layout.rect(x - size / 2, y - size / 2, size, size)
    end
    return tiles
end

Taca.WheelLayout = WheelLayout
