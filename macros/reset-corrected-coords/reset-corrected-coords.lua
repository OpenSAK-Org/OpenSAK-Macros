-- OpenSAK Macro
-- Name: Reset Corrected Coords
-- Author: GeePa
-- Version: 1.0
-- Requires-API: 3
-- Description: Delete corrected coordinates from all caches in the current filter. Converted from GSAK macro ResetCorrectedCoords.gsk by Kai Team
-- Permissions: write

local codes_corr = {}

for c in opensak.caches{ fields = {"corrected"} } do
    if c.corrected then codes_corr[#codes_corr + 1] = c.code end
end

if #codes_corr == 0 then
    opensak.message("No caches in the current filter have corrected coordinates.")
    return
end

if not opensak.confirm("Are you sure? This will clear all " .. #codes_corr .. " corrected coordinates in the current filter!") then return end

local start_time = os.time()

local count = opensak.transaction(function()
    local p = opensak.progress("Removing corrected coordinates", #codes_corr)
    local n = #codes_corr
    for i,code in ipairs(codes_corr) do
        
        opensak.clear_corrected(code)
        
        if not p:update(i, "Removing corrected coordinates on: " .. code) then 
            n = i
            break 
        end

    end
    p:close()
    return n
end)

local elapsed_time = os.time()-start_time

opensak.message(count .. " caches had their corrected coordinates cleared in " .. elapsed_time .. " seconds.", "Completed")



