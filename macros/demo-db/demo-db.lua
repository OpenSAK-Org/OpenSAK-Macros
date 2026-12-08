-- OpenSAK Macro
-- Name: Demo database
-- Author: nagisml
-- Version: 1.0
-- Requires-API: 5
-- Description: Creates a new database full of synthetic, anonymous caches, finds and logs, for trying macros, filters and screenshots or reproducing a bug without sharing your own data.
-- Permissions: write
-- Headless: yes

-- A port of OpenSAK's developer tool tools/demo_db/make_demo_db.py.
-- Everything is made up: GC codes, names, owners, finders, hints and log texts.
-- Coordinates are random points around a centre: most caches close by, fewer
-- the further away, a few anywhere in the world. The same settings and seed
-- give the same database (but not the same one as the Python script, whose
-- random generator differs).

local DEFAULT_CENTER = { lat = 47.3769, lon = 8.5417 } -- Zürich
local EARTH_KM = 6371.0
local MAX_KM = math.pi * EARTH_KM -- half the circumference: the antipode
local ALPHA = 0.9                 -- Lomax tail: smaller = longer tail

-- ── Dates as day numbers (days since 1970-01-01) ────────────────────────────
-- Own arithmetic instead of os.time(), which depends on the local time zone.

local function days_from_civil(y, m, d)
    y = (m <= 2) and (y - 1) or y
    local era = (y >= 0 and y or y - 399) // 400
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = (153 * mp + 2) // 5 + d - 1
    local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468
end

local function civil_from_days(z)
    z = z + 719468
    local era = (z >= 0 and z or z - 146096) // 146097
    local doe = z - era * 146097
    local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
    local mp = (5 * doy + 2) // 153
    local d = doy - (153 * mp + 2) // 5 + 1
    local m = mp < 10 and mp + 3 or mp - 9
    return (m <= 2) and (y + 1) or y, m, d
end

local function iso_date(day)
    return string.format("%04d-%02d-%02d", civil_from_days(day))
end

local function iso_datetime(day, hour, minute)
    return string.format("%sT%02d:%02d:00", iso_date(day), hour or 0, minute or 0)
end

local function year_of(day)
    return (civil_from_days(day))
end

local function is_weekend(day)
    -- 1970-01-01 was a Thursday: (day + 3) % 7 is 0 on Monday … 6 on Sunday.
    return (day + 3) % 7 >= 5
end

local function parse_iso_day(text)
    local y, m, d = tostring(text or ""):match("^(%d%d%d%d)-(%d%d)-(%d%d)")
    if not y then return nil end
    return days_from_civil(tonumber(y), tonumber(m), tonumber(d))
end

-- ── Random numbers ──────────────────────────────────────────────────────────
-- Lua has no gauss/lognormal/beta, so they are built from math.random().

local rand = math.random

local function randrange(a, b) -- a <= n < b, like Python's randrange
    return rand(a, b - 1)
end

local function pick(list)
    return list[rand(1, #list)]
end

local spare_gauss
local function gauss(mu, sigma) -- Box-Muller
    local z
    if spare_gauss then
        z, spare_gauss = spare_gauss, nil
    else
        local u1, u2 = 1 - rand(), rand() -- u1 in (0, 1]
        local r = math.sqrt(-2 * math.log(u1))
        z, spare_gauss = r * math.cos(2 * math.pi * u2), r * math.sin(2 * math.pi * u2)
    end
    return mu + sigma * z
end

local function lognormal(mu, sigma)
    return math.exp(gauss(mu, sigma))
end

local function gamma(shape) -- Marsaglia-Tsang, scale 1
    if shape < 1 then
        return gamma(shape + 1) * (1 - rand()) ^ (1 / shape)
    end
    local d = shape - 1 / 3
    local c = 1 / math.sqrt(9 * d)
    while true do
        local x, v
        repeat
            x = gauss(0, 1)
            v = 1 + c * x
        until v > 0
        v = v * v * v
        local u = 1 - rand()
        if math.log(u) < 0.5 * x * x + d - d * v + d * math.log(v) then
            return d * v
        end
    end
end

local function beta(a, b)
    local x = gamma(a)
    return x / (x + gamma(b))
end

-- Weighted choice: cumulative weights, binary search.
local function weighted_picker(items, weights)
    local cum, total = {}, 0
    for i, w in ipairs(weights) do
        total = total + w
        cum[i] = total
    end
    return function()
        local r = rand() * total
        local lo, hi = 1, #cum
        while lo < hi do
            local mid = (lo + hi) // 2
            if cum[mid] < r then lo = mid + 1 else hi = mid end
        end
        return items[lo]
    end
end

-- ── Geography ───────────────────────────────────────────────────────────────

local function make_distance(radius)
    -- Lomax (Pareto II) distance, scaled so that the median is *radius*.
    local scale = radius / (2 ^ (1 / ALPHA) - 1)
    return function()
        while true do
            local d = scale * ((1 - rand()) ^ (-1 / ALPHA) - 1)
            if d <= MAX_KM then return d end
        end
    end
end

local function destination(lat, lon, d_km, bearing) -- bearing in radians
    local phi1, lam1, delta = math.rad(lat), math.rad(lon), d_km / EARTH_KM
    local phi2 = math.asin(math.sin(phi1) * math.cos(delta)
        + math.cos(phi1) * math.sin(delta) * math.cos(bearing))
    local lam2 = lam1 + math.atan(math.sin(bearing) * math.sin(delta) * math.cos(phi1),
        math.cos(delta) - math.sin(phi1) * math.sin(phi2))
    return math.deg(phi2), (math.deg(lam2) + 540) % 360 - 180
end

local function round5(x)
    return math.floor(x * 100000 + 0.5) / 100000
end

-- ── Names and codes ─────────────────────────────────────────────────────────

local TYPES = { -- type, weight, D mean, T mean, containers
    { "Traditional Cache", 55, 1.7, 1.9, { "Micro", "Small", "Small", "Regular", "Regular", "Large", "Other" } },
    { "Unknown Cache", 19, 3.0, 2.0, { "Micro", "Small", "Small", "Regular", "Other", "Not chosen" } },
    { "Multi-cache", 10, 2.3, 2.4, { "Small", "Regular", "Regular", "Large", "Micro" } },
    { "Earthcache", 4, 2.2, 2.2, { "Other" } },
    { "Letterbox Hybrid", 3, 2.4, 2.2, { "Small", "Regular" } },
    { "Event Cache", 4, 1.0, 1.2, { "Other" } },
    { "Virtual Cache", 1.5, 1.8, 1.8, { "Other" } },
    { "Wherigo Cache", 1.5, 2.2, 2.0, { "Small", "Regular" } },
    { "Cache In Trash Out Event", 0.6, 1.0, 1.8, { "Other" } },
    { "Mega-Event Cache", 0.2, 1.0, 1.0, { "Other" } },
    { "Webcam Cache", 0.2, 1.2, 1.2, { "Other" } },
}

local SYL = { "ka", "lo", "mi", "ra", "ten", "bur", "gen", "sel", "wald", "berg", "tal", "see",
    "ho", "lin", "dorf", "brü", "ell", "fin", "ost", "ach", "rie", "mar", "zor", "wil" }
local WORDS = { "Bridge", "Mill", "Forest", "View", "Chapel", "Tower", "Creek", "Rock", "Path",
    "Garden", "Quarry", "Ridge", "Lake", "Castle", "Ruin", "Oak", "Station", "Bench",
    "Fountain", "Meadow", "Cave", "Spring", "Bunker", "Lookout", "Orchard", "Crossing" }
local THEMES = { "Puzzle", "Riddle", "Sudoku", "Cipher", "Night", "Kids", "History", "Nature",
    "Power Trail", "Bonus", "Series", "Quickie", "Picnic" }
local HINTS = { "", "Magnetisch", "Unter dem Stein", "Baumhöhle", "Look up" }

local function made_up_word()
    local parts = {}
    for i = 1, pick({ 2, 2, 3 }) do parts[i] = pick(SYL) end
    local w = table.concat(parts)
    return w:sub(1, 1):upper() .. w:sub(2)
end

local function code_for(n)
    local alphabet = "0123456789ABCDEFGHJKMNPQRTVWXYZ"
    n = n + 40000 -- GC codes have 4 characters after "GC" from here on
    local out = ""
    while n > 0 do
        local r = n % 31
        n = n // 31
        out = alphabet:sub(r + 1, r + 1) .. out
    end
    return "GC" .. out
end

local function dt_value(mean)
    local v = math.floor(gauss(mean, 0.8) * 2 + 0.5) / 2
    return math.min(5.0, math.max(1.0, v))
end

-- ── The form ────────────────────────────────────────────────────────────────

local function default_center()
    local ok, c = pcall(opensak.center)
    if ok and c and c.lat and c.lon and not (c.lat == 0 and c.lon == 0) then
        return opensak.coords.format(c.lat, c.lon)
    end
    return opensak.coords.format(DEFAULT_CENTER.lat, DEFAULT_CENTER.lon)
end

local function suggested_name()
    local name, n = "OpenSAK_Demo", 1
    while opensak.database_exists(name) do
        n = n + 1
        name = "OpenSAK_Demo_" .. n
    end
    return name
end

local today = parse_iso_day(os.date("!%Y-%m-%d"))

local v = opensak.form{
    title = "Create a demo database",
    remember = true,
    fields = {
        { type = "label", label = "Creates a <b>new</b> database with synthetic, anonymous caches, "
            .. "finds and logs. Your other databases are not touched." },
        { type = "text", id = "name", label = "Database name", default = suggested_name(),
          required = true, remember = false,
          tooltip = "Must not exist yet. The database goes into OpenSAK's default database folder." },
        { type = "group", label = "Caches", fields = {
            { type = "number", id = "caches", label = "Number of caches", default = 5000,
              min = 1, max = 100000, step = 500 },
            { type = "number", id = "found", label = "Found by the demo user", default = 2000,
              min = 0, max = 100000, step = 100 },
            { type = "text", id = "me", label = "Demo user name", default = "DemoCacher",
              required = true,
              tooltip = "Finder name of the demo user's own Found it / Attended / DNF logs." },
        } },
        { type = "group", label = "Area", fields = {
            { type = "text", id = "center", label = "Centre (home)", default = default_center(),
              required = true,
              tooltip = "Home of the demo cacher, in any format OpenSAK reads, "
                  .. "e.g. N47 22.614 E008 32.502. Default: the active centre point." },
            { type = "number", id = "radius", label = "Radius", default = 25, min = 0.1,
              max = 5000, decimals = 1, step = 5, suffix = " km",
              tooltip = "Half of the caches lie within this distance of the centre." },
            { type = "checkbox", id = "land", label = "Only on land, with country and state",
              default = true,
              tooltip = "Uses OpenSAK's boundary data (as Update location does). "
                  .. "Without it, caches can land in the sea and have no country/state." },
        } },
        { type = "group", label = "Reproducibility", fields = {
            { type = "number", id = "seed", label = "Random seed", default = 20261017,
              min = 0, max = 2147483647,
              tooltip = "The same seed, settings, reference date and boundary data give the same database." },
            { type = "date", id = "now", label = "Reference date", remember = false,
              tooltip = "\"Today\" of the demo data: the newest hidden, found and log dates." },
        } },
        { type = "checkbox", id = "switch", label = "Open the new database when done", default = true },
    },
    validate = function(f)
        local name = opensak.text.trim(f:get("name") or "")
        if name == "" then return "Enter a database name." end
        if opensak.database_exists(name) then
            return "A database named \"" .. name .. "\" exists already. Choose another name."
        end
        if (f:get("found") or 0) > (f:get("caches") or 0) then
            return "The demo user can't have found more caches than there are."
        end
        if not opensak.coords.parse(f:get("center") or "") then
            return "The centre isn't a coordinate OpenSAK can read."
        end
        if not parse_iso_day(f:get("now")) then
            return "The reference date isn't a date."
        end
    end,
}
if not v then return end -- cancelled

local DB_NAME = opensak.text.trim(v.name)
local N_CACHES = math.tointeger(v.caches) or math.floor(v.caches)
local N_FOUND = math.tointeger(v.found) or math.floor(v.found)
local ME = opensak.text.trim(v.me)
local RADIUS = v.radius
local SEED = math.tointeger(v.seed) or math.floor(v.seed)
local CENTER_LAT, CENTER_LON = opensak.coords.parse(v.center)
local NOW = parse_iso_day(v.now) or today
local NOW_YEAR = year_of(NOW)

-- Form validation doesn't run headless (opensak run --arg …): check again.
if DB_NAME == "" or opensak.database_exists(DB_NAME) then
    error("database \"" .. DB_NAME .. "\" exists already, or no name given")
end
if N_FOUND > N_CACHES then error("found must not be larger than caches") end
if not CENTER_LAT then error("centre is not a valid coordinate: " .. tostring(v.center)) end
if NOW_YEAR < 2002 then error("the reference date must be 2002 or later") end

math.randomseed(SEED)

-- ── Land check ──────────────────────────────────────────────────────────────

local use_land = v.land
if use_land and opensak.coords.location(CENTER_LAT, CENTER_LON) == nil then
    -- nil (not an empty table) means: no boundary data installed.
    use_land = false
    print("No boundary data installed: caches can lie in the sea and have no country/state.")
end

local distance_km = make_distance(RADIUS)

local function place()
    -- A random point, on land if possible: lat, lon, km from centre, country, state.
    -- The first point inside a country is taken, with or without a state:
    -- retrying for a state would push caches away from home wherever the
    -- boundary data has no states (e.g. a country without state polygons).
    local lat, lon, d
    for _ = 1, 200 do -- a centre far out at sea needs many tries
        d = distance_km()
        lat, lon = destination(CENTER_LAT, CENTER_LON, d, rand() * 2 * math.pi)
        lat, lon = round5(lat), round5(lon)
        if not use_land then return lat, lon, d, nil, nil end
        local loc = opensak.coords.location(lat, lon)
        if loc and loc.country then return lat, lon, d, loc.country, loc.state end
    end
    return lat, lon, d, nil, nil -- no land found: keep the last point
end

-- ── Generate everything in memory first ─────────────────────────────────────
-- Cancelling here leaves nothing behind: the database is only created after.

local function hidden_date()
    -- More caches every year, from 2001 to the reference year.
    local span = NOW_YEAR - 2001 + 1
    local year
    repeat
        year = 2001 + math.floor(span * math.sqrt(rand()))
    until year <= NOW_YEAR
    local start = days_from_civil(year, 1, 1)
    local stop = math.min(days_from_civil(year + 1, 1, 1), NOW)
    return start + randrange(0, math.max(1, stop - start))
end

local function owner_name()
    local w = made_up_word()
    if rand() < 0.4 then w = w .. pick({ "", "_", "-" }) .. randrange(10, 99) end
    return w
end

-- Owners: unique, shuffled, a few own many caches.
local owners, seen = {}, {}
for _ = 1, 900 do
    local o = owner_name()
    if not seen[o] then seen[o] = true; owners[#owners + 1] = o end
end
table.sort(owners)
for i = #owners, 2, -1 do
    local j = rand(1, i)
    owners[i], owners[j] = owners[j], owners[i]
end
local owner_weights = {}
for i = 1, #owners do owner_weights[i] = 1 / (i + 3) ^ 0.8 end
local pick_owner = weighted_picker(owners, owner_weights)
local owner_ids = {}
for _, o in ipairs(owners) do owner_ids[o] = tostring(randrange(1000000, 10000000)) end

local others = {}
for i = 1, 400 do others[i] = made_up_word() .. randrange(1, 999) end

local type_weights = {}
for i, t in ipairs(TYPES) do type_weights[i] = t[2] end
local pick_type = weighted_picker(TYPES, type_weights)

local function make_cache(i)
    local c = { code = code_for(i) }
    c.lat, c.lon, c.km, c.country, c.state = place()
    local t = pick_type()
    c.type = t[1]
    c.hidden_day = hidden_date()
    c.event = c.type:find("Event", 1, true) ~= nil
    local variant = rand(1, 4)
    if variant == 1 then
        c.name = made_up_word() .. " " .. pick(WORDS)
    elseif variant == 2 then
        c.name = pick(WORDS) .. " " .. made_up_word()
    elseif variant == 3 then
        c.name = pick(THEMES) .. ": " .. made_up_word() .. " #" .. randrange(1, 40)
    else
        c.name = made_up_word() .. "er " .. pick(WORDS) .. " " .. randrange(1, 12)
    end
    c.archived = rand() < (0.05 + 0.2 * (NOW_YEAR - year_of(c.hidden_day)) / 25 + (c.event and 0.5 or 0))
    local age_years = math.max((NOW - c.hidden_day) / 365, 0.1)
    c.find_count = c.event and 0 or math.floor(lognormal(math.log(8 * age_years ^ 0.8), 0.9))
    c.favorite_points = math.floor(c.find_count * beta(1.2, 12)
        * (c.type ~= "Traditional Cache" and 1.6 or 1))
    c.container = pick(t[5])
    c.difficulty = c.event and 1.0 or dt_value(t[3])
    c.terrain = c.event and 1.0 or dt_value(t[4])
    c.owner = pick_owner()
    c.available = c.archived or rand() > 0.04
    c.premium = rand() < 0.15
    c.hint = pick(HINTS)
    c.elevation = math.floor(math.min(4500.0, lognormal(math.log(350), 0.8)) + 0.5)
    return c
end

local p = opensak.progress("Demo database: placing caches", N_CACHES)
local caches = {}
for i = 1, N_CACHES do
    caches[i] = make_cache(i - 1)
    if i % 25 == 0 or i == N_CACHES then
        if not p:update(i, caches[i].code) then
            p:close()
            print("Cancelled - nothing was created.")
            return
        end
    end
end
p:close()

-- Finds: easier caches, the ones near home and non-archived ones more often.
-- Weighted sampling without replacement (Efraimidis-Spirakis): every cache
-- gets the key u^(1/w); the N_FOUND largest keys are found.
local function find_weight(c)
    local w = 1.0 / (1 + c.km / (4 * RADIUS)) -- most finds near home, the others on trips
    if c.type == "Traditional Cache" then w = w * 2.0 end
    if c.event then w = w * 1.5 end
    w = w / (1 + (c.difficulty + c.terrain - 2) * 0.35)
    if c.archived then w = w * 0.6 end
    return w
end

local keyed = {}
for i, c in ipairs(caches) do
    keyed[i] = { key = (1 - rand()) ^ (1 / find_weight(c)), cache = c }
end
table.sort(keyed, function(a, b) return a.key > b.key end)

-- Find days: a caching career from 2009 (or the last ~17 years), more days on
-- weekends, several finds on most days.
local start = math.max(days_from_civil(2009, 5, 1), NOW - 6000)
local days = {}
for d = start, NOW - 1 do
    local growth = 0.4 + (d - start) / math.max(1, NOW - start)
    if rand() < (is_weekend(d) and 0.32 or 0.06) * growth then days[#days + 1] = d end
end
if #days == 0 then days[1] = NOW - 1 end

local function first_day_from(day) -- index of the first find day >= day
    local lo, hi = 1, #days + 1
    while lo < hi do
        local mid = (lo + hi) // 2
        if days[mid] < day then lo = mid + 1 else hi = mid end
    end
    return lo
end

local n_found = math.min(N_FOUND, #caches)
for i = 1, n_found do
    local c = keyed[i].cache
    local first = first_day_from(c.hidden_day)
    local day = first <= #days and days[rand(first, #days)] or days[#days]
    if day < c.hidden_day then day = c.hidden_day end
    c.found = true
    c.found_day, c.found_h, c.found_m = day, randrange(8, 20), randrange(0, 60)
    c.ftf = rand() < 0.03
end
for _, c in ipairs(caches) do
    if not c.found and rand() < 0.02 then
        c.dnf = true
        c.dnf_day = pick(days)
    end
end

-- Logs per cache, oldest first.
local total_logs = 0
for _, c in ipairs(caches) do
    local entries = {}
    for _ = 1, math.min(c.find_count, randrange(0, 5)) do
        local when = c.hidden_day + randrange(1, math.max(2, NOW - c.hidden_day))
        entries[#entries + 1] = { "Found it", iso_datetime(when, randrange(7, 21), randrange(0, 60)), pick(others) }
    end
    if c.found then
        entries[#entries + 1] = { c.event and "Attended" or "Found it",
            iso_datetime(c.found_day, c.found_h, c.found_m), ME }
    end
    if c.dnf then
        entries[#entries + 1] = { "Didn't find it", iso_datetime(c.dnf_day, randrange(8, 20), randrange(0, 60)), ME }
    end
    if c.archived then
        entries[#entries + 1] = { "Archive", iso_datetime(NOW - randrange(1, 900), 12, 0), c.owner }
    end
    table.sort(entries, function(a, b) return a[2] < b[2] end)
    c.logs = entries
    total_logs = total_logs + #entries
end

-- ── Write the database ──────────────────────────────────────────────────────

local previous_db = opensak.database()
DB_NAME = opensak.create_database(DB_NAME)
opensak.switch_database(DB_NAME)

local cancelled = false
local ok, err = pcall(opensak.transaction, function()
    local wp = opensak.progress("Demo database: writing " .. N_CACHES .. " caches and "
        .. total_logs .. " logs", N_CACHES)
    for i, c in ipairs(caches) do
        opensak.insert{
            code = c.code, name = c.name, type = c.type, container = c.container,
            lat = c.lat, lon = c.lon,
            difficulty = c.difficulty, terrain = c.terrain,
            owner = c.owner, placed_by = c.owner,
            hidden = iso_date(c.hidden_day),
            available = c.available, archived = c.archived, premium = c.premium,
            country = c.country or false, state = c.state or false,
            favorite_points = c.favorite_points, find_count = c.find_count,
            elevation = c.elevation,
            hint = c.hint,
            description = { short = "Synthetic demo cache.",
                            long = "Synthetic demo cache - no real listing." },
            url = "https://coord.info/" .. c.code,
            found = c.found or false,
            found_date = c.found and iso_datetime(c.found_day, c.found_h, c.found_m) or false,
            ftf = c.ftf or false,
            dnf = c.dnf or false,
            dnf_date = c.dnf and iso_date(c.dnf_day) or false,
        }
        for _, e in ipairs(c.logs) do
            opensak.insert_log(c.code, { type = e[1], date = e[2], finder = e[3],
                                         text = "Synthetic demo log." })
        end
        if i % 25 == 0 or i == N_CACHES then
            if not wp:update(i, c.code) then
                cancelled = true
                error("cancelled")
            end
        end
    end
    -- Owner ids: one made-up id per owner (owner_id isn't an insert{} field).
    wp:update(N_CACHES, "owner ids")
    for owner, id in pairs(owner_ids) do
        opensak.sql_write("UPDATE caches SET owner_id = ? WHERE owner_name = ?", { id, owner })
    end
    wp:close()
end)

if not ok then
    if not v.switch and previous_db then opensak.switch_database(previous_db) end
    if cancelled then
        print("Cancelled. The database \"" .. DB_NAME .. "\" was created but left empty; "
            .. "delete it in File > Manage databases if you don't need it.")
        return
    end
    error(err, 0)
end

if not v.switch then opensak.switch_database(previous_db) end

local summary = string.format("%d caches (%d found by %s), %d logs -> database \"%s\"",
    N_CACHES, n_found, ME, total_logs, DB_NAME)
if not use_land then summary = summary .. "\n(no land check: some caches may lie in the sea)" end
opensak.message(summary, "Demo database")
