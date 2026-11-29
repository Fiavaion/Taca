local Load = require("spec.support.load")

describe("WheelLayout", function()
    local W

    before_each(function()
        Load.core()
        W = Taca.WheelLayout
    end)

    local function ring(...)
        local slices = {}
        for index, weight in ipairs({ ... }) do
            slices[index] = { id = "s" .. index, weight = weight }
        end
        return slices
    end

    local function direction(degrees, distance)
        local radians = math.rad(degrees)
        return distance * math.sin(radians), -distance * math.cos(radians)
    end

    describe("sectors", function()
        it("centres the first slice on south", function()
            assert.equals(180, W.sectors(ring(1, 1, 1))[1].centre)
            assert.equals(180, W.sectors(ring(2, 1, 1))[1].centre)
        end)

        it("makes 45 degree sectors for eight weight-1 slices", function()
            local sectors = W.sectors(ring(1, 1, 1, 1, 1, 1, 1, 1))
            assert.equals(8, #sectors)
            for index, sector in ipairs(sectors) do
                assert.equals(45, sector.span)
                assert.equals(1, sector.weight)
                assert.equals((157.5 + 45 * (index - 1)) % 360, sector.from)
                assert.equals((sector.from + 45) % 360, sector.to)
            end
        end)

        it("lays the Stop-first ring clockwise from 135 degrees", function()
            local sectors = W.sectors(ring(2, 1, 1, 1, 1, 1, 1))
            assert.same({ from = 135, to = 225, centre = 180, span = 90, weight = 2 }, sectors[1])
            assert.same({ from = 225, to = 270, centre = 247.5, span = 45, weight = 1 }, sectors[2])
            assert.same({ from = 315, to = 0, centre = 337.5, span = 45, weight = 1 }, sectors[4])
            assert.same({ from = 0, to = 45, centre = 22.5, span = 45, weight = 1 }, sectors[5])
            assert.same({ from = 90, to = 135, centre = 112.5, span = 45, weight = 1 }, sectors[7])
        end)

        it("defaults the weight to 1", function()
            local sectors = W.sectors({ { id = "a" }, { id = "b" } })
            assert.equals(1, sectors[1].weight)
            assert.equals(45, sectors[2].span)
        end)

        it("leaves unused units as a gap at the end", function()
            local sectors = W.sectors(ring(1, 1, 1, 1, 1))
            assert.equals(5, #sectors)
            assert.equals(337.5, sectors[5].from)
            assert.equals(22.5, sectors[5].to)
        end)

        it("refuses a total weight over 8 and bad weights", function()
            assert.same({ nil, "too_heavy" }, { W.sectors(ring(2, 2, 2, 2, 1)) })
            assert.same({ nil, "weight" }, { W.sectors(ring(1, 3)) })
            assert.same({ nil, "weight" }, { W.sectors(ring(0, 1)) })
            assert.same({ nil, "weight" }, { W.sectors(ring(1.5)) })
        end)

        it("accepts exactly 8 units and an empty ring", function()
            assert.is_table(W.sectors(ring(2, 2, 2, 2)))
            assert.same({}, W.sectors({}))
        end)
    end)

    describe("angleOf", function()
        it("is 0 north, 90 east, 180 south, 270 west", function()
            assert.equals(0, W.angleOf(0, -10))
            assert.equals(90, W.angleOf(10, 0))
            assert.equals(180, W.angleOf(0, 10))
            assert.equals(270, W.angleOf(-10, 0))
        end)

        it("handles diagonals", function()
            assert.is_near(45, W.angleOf(10, -10), 1e-9)
            assert.is_near(135, W.angleOf(10, 10), 1e-9)
            assert.is_near(225, W.angleOf(-10, 10), 1e-9)
            assert.is_near(315, W.angleOf(-10, -10), 1e-9)
        end)

        it("stays in [0, 360) just either side of north", function()
            local a = W.angleOf(-1e-9, -10)
            assert.is_true(a >= 0 and a < 360)
            assert.is_true(a > 359.99)
            assert.equals(0, W.angleOf(-0.0, -10))
            assert.equals(0, W.angleOf(0, 0))
        end)

        it("does not depend on distance", function()
            assert.is_near(W.angleOf(3, -4), W.angleOf(3000, -4000), 1e-9)
        end)
    end)

    describe("sliceAt", function()
        local stopFirst

        before_each(function()
            stopFirst = ring(2, 1, 1, 1, 1, 1, 1)
        end)

        it("selects nothing inside the dead radius and starts selecting on it", function()
            assert.is_nil(W.sliceAt(0, 89.9, stopFirst, 90))
            assert.is_nil(W.sliceAt(0, 0, stopFirst, 90))
            assert.equals(1, W.sliceAt(0, 90, stopFirst, 90))
            assert.equals(1, W.sliceAt(0, 91, stopFirst, 90))
        end)

        it("picks the same slice at 4 px and 4000 px when the dead radius allows", function()
            for degrees = 0, 359, 7 do
                local nearX, nearY = direction(degrees, 4)
                local farX, farY = direction(degrees, 4000)
                assert.equals(
                    W.sliceAt(nearX, nearY, stopFirst, 0),
                    W.sliceAt(farX, farY, stopFirst, 0),
                    "at " .. degrees
                )
            end
        end)

        it("selects straight down as the first slice, far outside the ring", function()
            assert.equals(1, W.sliceAt(0, 4000, stopFirst, 90))
            assert.equals(1, W.sliceAt(0, 4, stopFirst, 0))
        end)

        it("maps every integer degree to exactly one slice with no gaps", function()
            local sectors = W.sectors(stopFirst)
            local counts = {}
            for degrees = 0, 359 do
                -- probe mid-degree: sin/cos rounding makes an exact boundary ambiguous
                local dx, dy = direction(degrees + 0.5, 500)
                local hit = W.sliceAt(dx, dy, stopFirst, 90)
                assert.is_number(hit, "gap at " .. degrees)
                counts[hit] = (counts[hit] or 0) + 1
                -- exactly one sector contains this angle by its own bounds
                local containing = 0
                for _, s in ipairs(sectors) do
                    if (degrees - s.from) % 360 < s.span then
                        containing = containing + 1
                    end
                end
                assert.equals(1, containing, "overlap at " .. degrees)
            end
            assert.equals(90, counts[1])
            for index = 2, 7 do
                assert.equals(45, counts[index])
            end
        end)

        it("includes each from-boundary and excludes the to-boundary", function()
            -- stop sector is [135, 225): 135 is stop, 225 is slice 2, 134.9 is slice 7
            local function at(degrees)
                local dx, dy = direction(degrees, 500)
                return W.sliceAt(dx, dy, stopFirst, 90)
            end
            assert.equals(1, at(135.0001))
            assert.equals(7, at(134.9))
            assert.equals(1, at(224.9))
            assert.equals(2, at(225.1))
        end)

        it("wraps through 360 degrees", function()
            -- slice 4 is [315, 360), slice 5 is [0, 45)
            local function at(degrees)
                local dx, dy = direction(degrees, 500)
                return W.sliceAt(dx, dy, stopFirst, 90)
            end
            assert.equals(3, at(314.9))
            assert.equals(4, at(315.1))
            assert.equals(4, at(359.9))
            assert.equals(5, at(0))
            assert.equals(5, at(0.1))
            assert.equals(5, at(44.9))
            assert.equals(6, at(45.1))
            assert.equals(5, W.sliceAt(0, -500, stopFirst, 90))
            assert.equals(4, W.sliceAt(-0.001, -500, stopFirst, 90))
        end)

        it("selects nothing in the gap of a five-slice ring", function()
            local five = ring(1, 1, 1, 1, 1)
            -- sectors cover [157.5, 382.5) = up to 22.5; the gap is [22.5, 157.5)
            local function at(degrees)
                local dx, dy = direction(degrees, 500)
                return W.sliceAt(dx, dy, five, 90)
            end
            assert.is_nil(at(23))
            assert.is_nil(at(90))
            assert.is_nil(at(157))
            assert.equals(1, at(158))
            assert.equals(5, at(10))
            assert.equals(5, at(22))
        end)

        it("selects nothing for an invalid ring", function()
            assert.is_nil(W.sliceAt(0, 500, ring(2, 2, 2, 2, 2), 90))
        end)
    end)

    describe("tiles", function()
        it("centres each tile on its sector direction at the given radius", function()
            local tiles = W.tiles(960, 540, ring(1, 1, 1, 1), 300, 160)
            assert.equals(4, #tiles)
            -- first slice is south: straight below the centre
            assert.is_near(960, tiles[1].x + tiles[1].w / 2, 1e-9)
            assert.is_near(840, tiles[1].y + tiles[1].h / 2, 1e-9)
            for _, tile in ipairs(tiles) do
                assert.is_near(
                    300,
                    math.sqrt((tile.x + 80 - 960) ^ 2 + (tile.y + 80 - 540) ^ 2),
                    1e-9
                )
            end
        end)

        it("makes a weight-2 tile 1.5 times larger", function()
            local tiles = W.tiles(0, 0, ring(2, 1), 300, 160)
            assert.equals(240, tiles[1].w)
            assert.equals(240, tiles[1].h)
            assert.equals(160, tiles[2].w)
        end)

        it("refuses an invalid ring with the reason", function()
            assert.same({ nil, "too_heavy" }, { W.tiles(0, 0, ring(2, 2, 2, 2, 2), 300, 160) })
        end)

        it("does not overlap for the default sizes on any shipped ring", function()
            local S = Taca.Theme.SIZES
            local rings = {
                ring(2, 1, 1, 1, 1, 1, 1),
                ring(1, 1, 1, 1, 1, 1, 1, 1),
                ring(2, 2, 2, 2),
                ring(1, 1, 1, 1, 1),
            }
            for ringIndex, slices in ipairs(rings) do
                local tiles = W.tiles(960, 540, slices, S.wheelRadius, S.wheelTile)
                for i = 1, #tiles do
                    for j = i + 1, #tiles do
                        local a, b = tiles[i], tiles[j]
                        local apart = a.x + a.w <= b.x
                            or b.x + b.w <= a.x
                            or a.y + a.h <= b.y
                            or b.y + b.h <= a.y
                        assert.is_true(apart, "ring " .. ringIndex .. " tiles " .. i .. "/" .. j)
                    end
                end
            end
        end)

        it("keeps the shipped rings on the 1080p screen", function()
            local S = Taca.Theme.SIZES
            for _, context in ipairs({ "vehicle", "foot" }) do
                for ringIndex = 1, Taca.WheelConfig.ringCount(context) do
                    local slices = Taca.WheelConfig.ring(context, ringIndex)
                    for _, tile in ipairs(W.tiles(960, 540, slices, S.wheelRadius, S.wheelTile)) do
                        assert.is_true(tile.x >= 0 and tile.x + tile.w <= 1920)
                        assert.is_true(tile.y >= 0 and tile.y + tile.h <= 1080)
                    end
                end
            end
        end)
    end)
end)
