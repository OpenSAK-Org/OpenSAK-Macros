-- OpenSAK Macro
-- Name: Clear D/T ratings of lab caches
-- Author: ianwok
-- Version: 1.2
-- Requires-API: 3
-- Description: Clears the D/T ratings of lab caches within the current filter
-- Permissions: write
-- Headless: yes

-- This macro clears the difficulty and terrain ratings of all Lab caches in the current filter

local msg = ""

local count = opensak.transaction(function()
    local count = 0
  
    for c in opensak.caches{ fields = {"type", "difficulty", "terrain"} } do        
        -- Look for Lab caches with at least one of difficulty and terrain set and when
        -- found remove both difficulty and terrain
        if c.type == "Lab Cache" and (c.difficulty or c.terrain) then
            opensak.update(c.code, {difficulty = false, terrain = false})           
            count = count + 1
        end
    end
    return count
end)

msg=string.format("clear-dt-labs updated %d caches", count)
opensak.message(msg, "clear-dt-labs")
