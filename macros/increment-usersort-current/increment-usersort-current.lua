-- OpenSAK Macro
-- Name: Increment User_sort (current cache)
-- Author: FriedrGo
-- Version: 0.1
-- Requires-API: 3
-- Description: Gives the selected cache the next free user_sort number (highest in the database + increment -default 1-).
-- Permissions: write
-- Headless: no
--
-- How it works
--   1. Takes the cache selected in the grid.
--   2. Looks up the highest number in field user_sort and increments it by INCREMENT
--   3. Writes the new user_sort

---------------------------------------------------------------------
-- Settings you can change
---------------------------------------------------------------------

-- Increment
local INCREMENT = 1

local TITLE = "Increment User_sort"

---------------------------------------------------------------------
-- 1. The selected cache
---------------------------------------------------------------------

if not opensak.update then
  opensak.message("This macro needs a build of OpenSAK 1.22.0 or newer.", TITLE)
  return
end

local c = opensak.current()
if not c then
  opensak.message("Select a cache in the list first.", TITLE)
  return
end

---------------------------------------------------------------------
-- 2. Look up highest number in field user_sort and increment it
---------------------------------------------------------------------
local rows = opensak.sql("SELECT MAX(user_sort) AS m FROM caches WHERE parent_gc_code IS NULL")
local max_user_sort = rows[1] and rows[1].m or 0

local new_user_sort = max_user_sort + INCREMENT

---------------------------------------------------------------------
-- 3. Write
---------------------------------------------------------------------

opensak.update(c.code, { user_sort = new_user_sort })
opensak.message(c.code .. ": user_sort set to " .. new_user_sort .. ".", TITLE)
