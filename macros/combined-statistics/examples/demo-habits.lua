-- OpenSAK Macro
-- Name: Demo habits
-- Author: FriedrGo
-- Version: 0.5
-- Requires-API: 5
-- Description: Gives the two demo databases the habits of a real cacher, for trying combined_statistics.lua
-- Permissions: write
-- Network: api.opentopodata.org, api.open-meteo.com
-- Headless: no
--
-- How it works:
-- demo-db.lua makes the caches, finds and logs of DemoCacher, but not the
-- habits a cacher has in keeping their data, listed below. This macro adds what
-- is missing, so that combined_statistics.lua has more to show. It reads both
-- databases, lists what it would change, and writes only after a Yes. What
-- already follows the habits is left alone, so it can be run again at any time.
--
-- In the database of the finds:
--   - logs: only DemoCacher's own logs and the publish logs are kept; no logs
--     are added
--   - user data 4: the date of the publish log, or the hidden date if there is
--     no publish log; a date already there is kept
--   - difficulty and terrain: empty for Lab Caches, waymarks and benchmarks;
--     a code starting with "WM" is a waymark, whatever its type
-- In both databases:
--   - country, state and county, where empty, from OpenSAK's boundary data
--   - elevation, where empty, from Open Topo Data, else from Open-Meteo. The
--     lookup comes from update-elevation-current.lua, but asks for many caches at
--     once, as a macro may only send 200 web requests per run. Corrected
--     coordinates are used where a cache has them.
--
-- Known limitations:
-- - ONLY FOR DEMO DATA. The macro deletes logs and ratings. There is no undo:
--   never enter the names of your real databases.
-- - The coordinates of caches without an elevation are sent to the two elevation
--   services, before the question. OpenSAK asks before it contacts them.
-- - If a service fails, it is not asked again in this run. Run the macro again
--   later for the elevations still missing.
-- - The owner of the owned caches, and where most of the caches are, are only
--   checked.
-- - Each database is written in one step, all or nothing. Cancel while the second
--   one is written leaves the first one changed.
-- - OpenSAK clears the active filter when the macro switches databases.

---------------------------------------------------------------------
-- Settings you can change
---------------------------------------------------------------------

local TITLE = "Demo habits"

-- The two demo databases, as in combined_statistics.lua.
local FOUND_DATABASE = "Found"
local PLACED_DATABASE = "Placed"
local ME = "DemoCacher"              -- finder name of the finds, owner of the owned caches

-- Finds whose type contains one of these words have no difficulty and terrain.
-- Lower case; upper and lower case in the type don't matter.
local UNRATED_TYPES = { "lab cache", "waymark", "benchmark" }

-- Open Topo Data elevation models, tried in this order for each point. Models
-- that include the sea floor are left out, as in update-elevation-current.lua.
local TOPO_DATASETS = { "nzdem8m", "ned10m", "eudem25m", "srtm30m", "aster30m" }

-- Where the caches should mostly be; only checked.
local MAIN_COUNTRY = "Germany"
local OWNED_COUNTY = "Berlin Mitte"

---------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------

local PUBLISH = "Publish Listing"
local DEMO_TEXT = "Synthetic demo log."   -- the log text demo-db.lua writes
local PROGRESS_EVERY = 25                 -- caches between two updates of the progress window

-- Text compared without case and outer spaces; nil gives "".
local function norm(s) return opensak.text.lower(opensak.text.trim(s or "")) end

-- Whether nothing is stored in a text field.
local function empty(s) return s == nil or opensak.text.trim(s) == "" end

-- The date in *s* if it is a valid "YYYY-MM-DD", else nil.
local function valid_date(s)
  s = opensak.text.trim(s or "")
  return s:match("^%d%d%d%d%-%d%d%-%d%d$") and opensak.date.parse(s) and s or nil
end

-- Whether cache *c* has no difficulty and terrain: its type contains a word of
-- UNRATED_TYPES, or it is a waymark imported as another type, told by its code
-- starting with "WM".
local function is_unrated(c)
  if c.code:upper():sub(1, 2) == "WM" then return true end
  for _, word in ipairs(UNRATED_TYPES) do
    if norm(c.type):find(word, 1, true) then return true end
  end
  return false
end

-- A real elevation in the range the elevation field accepts, or nil.
local function valid_elevation(v)
  if type(v) ~= "number" or v ~= v then return nil end   -- v ~= v: NaN
  if v < -1000 or v > 10000 then return nil end
  return v
end

-- Calls a JSON web service. Returns the decoded answer, or nil and an error text.
local function get_json(url)
  local ok, body, info = pcall(opensak.get_url, url, { timeout = 20 })
  if not ok then return nil, tostring(body) end
  local okj, data = pcall(opensak.json.decode, body)
  if info.status ~= 200 then
    -- both services explain what went wrong in the JSON body
    local reason = okj and type(data) == "table" and (data.error or data.reason)
    local why = type(reason) == "string" and (": " .. reason) or ""
    return nil, "HTTP " .. info.status .. why
  end
  if not okj or type(data) ~= "table" then return nil, "unreadable answer" end
  return data
end

-- The elevation services. Each takes a list of points ({ lat =, lon = }, at most
-- POINTS_PER_CALL) and returns a table: position in the list → elevation, without
-- the points it has no data for. If the whole call failed: nil and an error text.
local POINTS_PER_CALL = 100          -- the limit of both services

-- Open Topo Data. Free public API: at most 1 call per second (OpenSAK waits that
-- long by itself) and 1000 calls per day.
local function topo_lookup(points)
  local places = {}
  for i, pt in ipairs(points) do places[i] = string.format("%.6f,%.6f", pt.lat, pt.lon) end
  local data, why = get_json("https://api.opentopodata.org/v1/" .. table.concat(TOPO_DATASETS, ",")
    .. "?locations=" .. table.concat(places, "%7C"))     -- %7C: "|"
  if not data then return nil, why end
  if data.status ~= "OK" or type(data.results) ~= "table" then
    return nil, tostring(data.error or data.status)
  end
  local out = {}
  for i = 1, #points do
    local res = data.results[i]
    out[i] = type(res) == "table" and valid_elevation(res.elevation) or nil
  end
  return out
end

-- Open-Meteo, Copernicus GLO-90. Free for non-commercial use; data CC BY 4.0,
-- attribution required (shown in the report).
local function meteo_lookup(points)
  local lats, lons = {}, {}
  for i, pt in ipairs(points) do
    lats[i], lons[i] = string.format("%.6f", pt.lat), string.format("%.6f", pt.lon)
  end
  local data, why = get_json("https://api.open-meteo.com/v1/elevation?latitude="
    .. table.concat(lats, ",") .. "&longitude=" .. table.concat(lons, ","))
  if not data then return nil, why end
  if type(data.elevation) ~= "table" then return nil, "no elevations in the answer" end
  local out = {}
  for i = 1, #points do out[i] = valid_elevation(data.elevation[i]) end
  return out
end

-- The elevations of a list of points: from Open Topo Data, as its models are more
-- detailed, and from Open-Meteo for the points still missing. *state* is a table
-- kept between the calls: a service that failed has its error text in
-- state.topo_err or state.meteo_err and is not asked again. state.meteo_used is
-- set once an elevation comes from Open-Meteo.
local function lookup(points, state)
  local out, missing = {}, {}
  if not state.topo_err then
    local res, why = topo_lookup(points)
    if res then out = res else state.topo_err = why end
  end
  for i, pt in ipairs(points) do
    if not out[i] then missing[#missing + 1] = { lat = pt.lat, lon = pt.lon, i = i } end
  end
  if #missing > 0 and not state.meteo_err then
    local res, why = meteo_lookup(missing)
    if not res then state.meteo_err = why end
    for k, pt in ipairs(missing) do
      if res and res[k] then out[pt.i], state.meteo_used = res[k], true end
    end
  end
  return out
end

-- The changes to one database. Returns an object with these methods (called
-- with a dot):
--   fields(code)       the table of field changes of a cache, for opensak.update
--   count(text, n)     count n changes (default 1) under this text, for the question
--   note(text)         something to tell the user that the macro doesn't change
--   lines()            the counted changes as a list of texts
-- and the lists .todo ({ code =, fields = } per cache) and .notes
local function new_plan(database)
  local plan = { database = database, todo = {}, notes = {} }
  local by_code, order, counted = {}, {}, {}
  function plan.fields(code)
    if not by_code[code] then
      by_code[code] = {}
      plan.todo[#plan.todo + 1] = { code = code, fields = by_code[code] }
    end
    return by_code[code]
  end
  function plan.count(text, n)
    if not counted[text] then order[#order + 1], counted[text] = text, 0 end
    counted[text] = counted[text] + (n or 1)
  end
  function plan.note(text) plan.notes[#plan.notes + 1] = text end
  function plan.lines()
    local out = {}
    for _, text in ipairs(order) do out[#out + 1] = "- " .. text .. ": " .. counted[text] end
    return out
  end
  return plan
end

---------------------------------------------------------------------
-- 1. Check the databases
---------------------------------------------------------------------

if not opensak.get_url then
  opensak.message("This macro needs OpenSAK 1.23.0 or newer.", TITLE)
  return
end
if FOUND_DATABASE == PLACED_DATABASE then
  opensak.message("FOUND_DATABASE and PLACED_DATABASE must be two different databases.", TITLE)
  return
end
for _, name in ipairs{ FOUND_DATABASE, PLACED_DATABASE } do
  if not opensak.database_exists(name) then
    opensak.message("There is no database \"" .. name .. "\". Make it with demo-db.lua, "
      .. "or change the name at the top of this macro.", TITLE)
    return
  end
end

---------------------------------------------------------------------
-- 2. Read the caches
---------------------------------------------------------------------
-- Everything is read and worked out before the question, so Cancel in this
-- progress window changes nothing.

local function cache_count(database)
  return opensak.sql("SELECT COUNT(*) AS n FROM caches", nil, { database = database })[1].n
end

-- One step per cache read, and one per cache worked on in step 3.
local total = 2 * (cache_count(FOUND_DATABASE) + cache_count(PLACED_DATABASE))
local progress = opensak.progress(TITLE .. ": checking", total)
local step = 0

-- Moves the bar on by one cache. Ends the macro if Cancel was pressed.
local function advance(text)
  step = step + 1
  if step % PROGRESS_EVERY == 0 and not progress:update(step, text) then
    progress:close()
    opensak.message("Cancelled. Nothing was changed.", TITLE)
    opensak.exit()
  end
end

-- All caches of a database, as a list.
local function read_caches(database)
  local list = {}
  for c in opensak.caches{ all = true, database = database,
      fields = { "type", "owner", "found", "found_date", "hidden", "lat", "lon", "country",
                 "state", "county", "elevation", "user_data",
                 "difficulty", "terrain", "corrected" } } do
    list[#list + 1] = c
    advance("Reading " .. database .. ": " .. c.code)
  end
  return list
end

local found_caches = read_caches(FOUND_DATABASE)
local placed_caches = read_caches(PLACED_DATABASE)
local found_plan = new_plan(FOUND_DATABASE)
local placed_plan = new_plan(PLACED_DATABASE)

---------------------------------------------------------------------
-- 3. Both databases: country, state and county
---------------------------------------------------------------------

-- Only empty fields are filled. A state or county is only taken if the cache is
-- in the same country as the boundary data says.
local function plan_regions(plan, caches)
  local no_boundaries = false
  for _, c in ipairs(caches) do
    advance("Checking " .. plan.database .. ": " .. c.code)
    if not no_boundaries and (empty(c.country) or empty(c.state) or empty(c.county)) then
      local loc = opensak.coords.location(c.lat, c.lon)
      if not loc then
        no_boundaries = true
      elseif loc.country and (empty(c.country) or norm(c.country) == norm(loc.country)) then
        local filled = false
        for _, field in ipairs{ "country", "state", "county" } do
          if empty(c[field]) and not empty(loc[field]) then
            c[field] = loc[field]
            plan.fields(c.code)[field] = loc[field]
            filled = true
          end
        end
        if filled then plan.count("caches that get their country, state or county") end
      end
    end
  end
  if no_boundaries then
    plan.note("No boundary data is installed, so countries, states and counties were not filled in.")
  end
end

plan_regions(found_plan, found_caches)
plan_regions(placed_plan, placed_caches)
progress:close()

---------------------------------------------------------------------
-- 4. Database of the finds: logs, publish dates and ratings
---------------------------------------------------------------------

local finds, not_found = {}, 0
for _, c in ipairs(found_caches) do
  if c.found and c.found_date then finds[#finds + 1] = c else not_found = not_found + 1 end
end
if not_found > 0 then
  found_plan.note(not_found .. " caches are not found, or have no found date. They are left as they are, "
    .. "apart from their logs, regions and elevations.")
end

-- What the logs tell: the date of each cache's first publish log, the number of
-- own logs, and the number of logs that demo-db.lua didn't write.
local publish_log = {}
local own_logs, foreign_text = 0, 0
for r in opensak.sql_each([[
    SELECT c.gc_code AS code, l.log_type AS type, date(l.log_date) AS day,
           l.finder AS finder, l.text AS text
    FROM logs l JOIN caches c ON c.id = l.cache_id
    ORDER BY l.log_date, l.id]], nil, { database = FOUND_DATABASE }) do
  if r.text ~= DEMO_TEXT then foreign_text = foreign_text + 1 end
  if r.type == PUBLISH then
    publish_log[r.code] = publish_log[r.code] or r.day
  elseif norm(r.finder) == norm(ME) then
    own_logs = own_logs + 1
  end
end

-- Without a single own log, ME is probably wrong, and all logs would be deleted.
if own_logs == 0 then
  opensak.message("There are no logs by \"" .. ME .. "\" in \"" .. FOUND_DATABASE
    .. "\". Check ME at the top of this macro. Nothing was changed.", TITLE)
  return
end

-- Logs to delete: all but the own ones and the publish logs. Used for the count
-- here and for deleting in step 7, so both always mean the same logs.
local OTHER_LOGS = "FROM logs WHERE log_type <> '" .. PUBLISH
  .. "' AND (finder IS NULL OR lower(trim(finder)) <> ?)"
local other_logs = opensak.sql("SELECT COUNT(*) AS n " .. OTHER_LOGS, { norm(ME) },
  { database = FOUND_DATABASE })[1].n
if other_logs > 0 then found_plan.count("logs by others DELETED", other_logs) end

local wrong_dates, no_date, in_main = 0, 0, 0
for _, c in ipairs(finds) do
  -- User data 4: the date of the publish log, else the hidden date. Anything
  -- already there is kept.
  local stored = c.user_data and c.user_data[4]
  if empty(stored) then
    local published = publish_log[c.code]
    local day = published or c.hidden
    if day then
      found_plan.fields(c.code).user_data = { [4] = day }
      found_plan.count(published and "finds that get the date of their publish log in user data 4"
        or "finds without a publish log that get their hidden date in user data 4")
    else
      no_date = no_date + 1
    end
  elseif not valid_date(stored) then
    wrong_dates = wrong_dates + 1
  end

  -- Difficulty and terrain; false clears a field.
  if is_unrated(c) and (c.difficulty or c.terrain) then
    local fields = found_plan.fields(c.code)
    fields.difficulty, fields.terrain = false, false
    found_plan.count("Lab Caches, waymarks and benchmarks whose difficulty and terrain are DELETED")
  end

  if norm(c.country) == norm(MAIN_COUNTRY) then in_main = in_main + 1 end
end

if wrong_dates > 0 then
  found_plan.note(wrong_dates .. " finds have something other than a date (YYYY-MM-DD) in user data 4.")
end
if no_date > 0 then
  found_plan.note(no_date .. " finds have neither a publish log nor a hidden date, so user data 4 stays empty.")
end
if in_main * 2 < #finds then
  found_plan.note("Only " .. in_main .. " of " .. #finds .. " finds are in " .. MAIN_COUNTRY
    .. ". This depends on the centre chosen in demo-db.lua.")
end

---------------------------------------------------------------------
-- 5. Both databases: elevation
---------------------------------------------------------------------

-- All caches without an elevation, with the point to look up.
local points = {}
for _, part in ipairs{ { found_plan, found_caches }, { placed_plan, placed_caches } } do
  for _, c in ipairs(part[2]) do
    local at = c.corrected or c
    if not c.elevation and at.lat and at.lon then
      points[#points + 1] = { lat = at.lat, lon = at.lon, code = c.code, plan = part[1] }
    end
  end
end

local services = {}                  -- what lookup() remembers between its calls
if #points > 0 then
  local p = opensak.progress(TITLE .. ": looking up elevations", #points)
  local missing = {}                 -- plan → number of caches still without an elevation
  for first = 1, #points, POINTS_PER_CALL do
    if not p:update(first - 1, (first - 1) .. " of " .. #points .. " caches") then
      p:close()
      opensak.message("Cancelled. Nothing was changed.", TITLE)
      return
    end
    local batch = table.move(points, first, math.min(first + POINTS_PER_CALL - 1, #points), 1, {})
    local elevations = lookup(batch, services)
    for i, pt in ipairs(batch) do
      if elevations[i] then
        -- One decimal, like update-elevation-current.lua.
        pt.plan.fields(pt.code).elevation = tonumber(string.format("%.1f", elevations[i]))
        pt.plan.count("caches that get their elevation")
      else
        missing[pt.plan] = (missing[pt.plan] or 0) + 1
      end
    end
  end
  p:close()
  local errors = (services.topo_err and (" Open Topo Data: " .. services.topo_err .. ".") or "")
    .. (services.meteo_err and (" Open-Meteo: " .. services.meteo_err .. ".") or "")
  for _, plan in ipairs{ found_plan, placed_plan } do
    if missing[plan] then
      plan.note(missing[plan] .. " caches still have no elevation." .. errors)
    end
  end
end
-- Open-Meteo's data must be credited where it is used.
local credit = services.meteo_used and ("\n\nSome elevations: Open-Meteo (open-meteo.com), Copernicus DEM "
  .. "GLO-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018, provided under "
  .. "COPERNICUS by the European Union and ESA, CC BY 4.0.") or ""

---------------------------------------------------------------------
-- 6. Check the owned caches, and ask
---------------------------------------------------------------------

local owned, others, in_county = 0, 0, 0
for _, c in ipairs(placed_caches) do
  if norm(c.owner) == norm(ME) then
    owned = owned + 1
    if norm(c.county) == norm(OWNED_COUNTY) then in_county = in_county + 1 end
  else
    others = others + 1
  end
end
if others > 0 then
  placed_plan.note(others .. " caches are not owned by " .. ME .. ". They are not deleted.")
end
if in_county * 2 < owned then
  placed_plan.note("Only " .. in_county .. " of " .. owned .. " owned caches are in "
    .. OWNED_COUNTY .. ". This depends on the centre chosen in demo-db.lua.")
end

-- The notes of both databases, for the question and the report.
local notes = {}
for _, plan in ipairs{ found_plan, placed_plan } do
  for _, n in ipairs(plan.notes) do notes[#notes + 1] = "- " .. plan.database .. ": " .. n end
end
local notes_text = #notes > 0 and ("\n\nNot changed by this macro:\n" .. table.concat(notes, "\n")) or ""

-- What to do in each database. Only databases with changes are written.
local plans, question = {}, {}
for _, plan in ipairs{ found_plan, placed_plan } do
  local lines = plan.lines()
  if #lines > 0 then
    plans[#plans + 1] = plan
    question[#question + 1] = "Whole database \"" .. plan.database .. "\":\n" .. table.concat(lines, "\n")
  end
end
if #plans == 0 then
  opensak.message("Both databases already follow the habits." .. notes_text, TITLE)
  return
end

-- Logs that demo-db.lua didn't write can mean that this is a real database.
local warning = foreign_text > 0 and ("\n\nCAREFUL: " .. foreign_text .. " logs in \"" .. FOUND_DATABASE
  .. "\" were not written by demo-db.lua. Is this really a demo database?") or ""
if not opensak.confirm(table.concat(question, "\n\n") .. notes_text .. warning
    .. "\n\nThis can't be undone. Make these changes?") then
  return
end

---------------------------------------------------------------------
-- 7. Write
---------------------------------------------------------------------
-- Macros can only change the active database, so it is switched for each part
-- and switched back at the end, also after an error or Cancel.

local previous_database = opensak.database()
local cancelled, written = false, {}

local ok, err = pcall(function()
  for _, plan in ipairs(plans) do
    if opensak.database() ~= plan.database then opensak.switch_database(plan.database) end
    local p = opensak.progress(TITLE .. ": writing " .. plan.database, #plan.todo)
    local done, why = pcall(opensak.transaction, function()
      if plan == found_plan and other_logs > 0 then
        p:update(0, "Deleting logs by others")
        opensak.sql_write("DELETE " .. OTHER_LOGS, { norm(ME) })
      end
      for i, t in ipairs(plan.todo) do
        if (i % PROGRESS_EVERY == 0 or i == #plan.todo) and not p:update(i, t.code) then
          cancelled = true
          error("cancelled")         -- an error is what makes the transaction undo
        end
        opensak.update(t.code, t.fields)
      end
    end)
    p:close()
    if not done then error(why, 0) end
    written[#written + 1] = plan.database
  end
end)
if opensak.database() ~= previous_database then opensak.switch_database(previous_database) end
opensak.refresh()

---------------------------------------------------------------------
-- 8. Report
---------------------------------------------------------------------

local written_text = #written > 0 and ("Changed: " .. table.concat(written, ", ") .. ".")
  or "Nothing was changed."
if cancelled then
  opensak.message("Cancelled. " .. written_text, TITLE)
  return
end
-- A real error is passed on, so OpenSAK reports it as usual.
if not ok then
  print(written_text)
  error(err, 0)
end
print(table.concat(question, "\n"))
opensak.message(written_text .. notes_text .. credit, TITLE)
