-- OpenSAK Macro
-- Name: Reset Corrected Coords
-- Author: GeePa
-- Version: 1.0
-- Requires-API: 3
-- Description: Delete corrected coordinates from all caches in the current filter. Converted from GSAK macro ResetCorrectedCoords.gsk by Kai Team
-- Permissions: write

local start_time
local count

function roundDecimal(num, decimalPlaces)
    local mult = 10^(decimalPlaces or 0)
    return math.floor(num * mult + 0.5) / mult
end

if not opensak.confirm("Are you sure? This will clear the corrected coordinates of all caches in the current filter!") then return end

local start_time = os.time()

local numcodes = opensak.count()

local count = opensak.transaction(function()
    local n = 0
    local p = opensak.progress("Removing corrected coordinates", numcodes)
    for c in opensak.caches{ fields = {"corrected"} } do
        if c.corrected then
            opensak.clear_corrected(c.code)
            n = n + 1
            if not p:update(n, "Removing coorected coordinates on: " .. c.code) then 
               break 
            end   
        end
    end
    p:close()
    return n
end)

local elapsed_time = os.time()-start_time

opensak.message(count .. " caches had their corrected coordinates cleared in " .. roundDecimal(elapsed_time,1) .. " seconds.", "Completed")


