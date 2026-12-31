-- OpenSAK Macro
-- Name: Export to CacheDB (beta)
-- Author: nagisml
-- Version: 0.1
-- Requires-API: 6
-- Description: BETA: writes the chosen databases as a GSAK backup ZIP that the Android app CacheDB can import
-- Permissions: write-files
-- Headless: yes

--[[
CacheDB imports GSAK backups: a ZIP holding one folder per database, each
with a sqlite.db3 in GSAK's layout:

  <database>/sqlite.db3

CacheDB no longer needs GSAK's GSAKValid.txt and GsakData.txt to import
one, so they are left out. CacheDB copies the folders as they are and reads the tables Caches,
CacheMemo, Attributes, CacheImages, Logs, LogMemo, Waypoints, WayMemo and
Custom (OpenSAK issue #1401). Since CacheDB's own export writes the same
layout, GSAK can restore it, and OpenSAK's GSAK import can read it back
(found/DNF status, user flags, notes, corrected coordinates and user
waypoints are in sqlite.db3).

The tables are written as in the gdak-export macro (GSAK's own table
definitions), plus Custom and CustomLocal for the custom fields. OpenSAK
keeps no images, so CacheImages and LogImages are created but stay empty.

A macro has one database of its own (opensak.macro_db(), next to the
macro file), and it is the only database opensak.zip_files() takes. So
each database is written to it in turn and appended to the ZIP as
<database>/sqlite.db3 ({ append = true }) before the next one replaces
its tables. The databases themselves are only read: the active one
directly, the others with opensak.attach().

The ZIP is built in OpenSAK's temp folder and moved to the chosen folder
only when it is complete, so a cancelled or failed run leaves no half
backup there (and an existing ZIP as it was).

After each database, its tables are dropped and the macro's database is
compacted with opensak.maintenance.compact("macro") (OpenSAK #1413), so
the next one starts in an empty file. Without that function the macro
still runs, but the work file keeps the size of the largest database.

Version 0.1: needs macro API 6 (OpenSAK 1.24: opensak.zip_files() with
append), so it does not run before the first 1.24 beta.
]]

-- ── Settings ────────────────────────────────────────────────────────────────

-- From the form (remembered between runs). Headless, give them with --arg;
-- with --yes a setting left out takes its remembered value or the default:
--   opensak run cachedb-export.lua --db "My caches" --arg databases="My caches"
--       --arg folder="D:/Phone" --arg file_name=CacheDB.zip --yes
--   databases      comma-separated database names (default: the active one)
--   active_filter  yes: the active database only with the caches of the
--                  active filter; no (default): all its caches
--   max_logs       newest logs kept per cache; 0 (default) = all of them
--   custom_fields  yes (default): export the custom fields
--   folder         folder the ZIP goes to (default: OpenSAK's temp folder)
--   file_name      name of the ZIP (default CacheDB.zip); {date} = today
--   overwrite      yes (default): replace a ZIP of that name

local ACTIVE = opensak.database()

local db_names = {}
for _, db in ipairs(opensak.databases()) do db_names[#db_names + 1] = db.name end

-- The database list is remembered here instead of by the form: a
-- remembered name that was renamed or deleted since would make the form fail.
local saved = opensak.settings.load() or {}
local default_dbs = {}
do
    local exists = {}
    for _, name in ipairs(db_names) do exists[name] = true end
    for _, name in ipairs(type(saved.databases) == "table" and saved.databases or {}) do
        if exists[name] then default_dbs[#default_dbs + 1] = name end
    end
    if #default_dbs == 0 then default_dbs = { ACTIVE } end
end

local settings = opensak.form{
    title = "Export to CacheDB (beta)",
    id = "Export to CacheDB",          -- keeps the values remembered so far
    remember = true,
    fields = {
        { type = "label", label = "Writes a GSAK backup ZIP for CacheDB: one folder "
              .. "per database, each with a sqlite.db3."
              .. "<br><b>Beta version:</b> check the result in CacheDB before you rely on it." },
        { type = "checklist", id = "databases", label = "Databases", options = db_names,
          default = default_dbs, remember = false },
        { type = "checkbox", id = "active_filter",
          label = "Active database: only the caches of the active filter", default = false },
        { type = "number", id = "max_logs", label = "Logs per cache (0 = all)",
          default = 0, min = 0 },
        { type = "checkbox", id = "custom_fields", label = "Export custom fields", default = true },
        { type = "separator" },
        { type = "folder", id = "folder", label = "Save ZIP in", default = opensak.temp_dir(),
          required = true },
        { type = "text", id = "file_name", label = "ZIP file name", default = "CacheDB.zip",
          required = true, tooltip = "{date} is replaced by today's date (YYYY-MM-DD)" },
        { type = "checkbox", id = "overwrite", label = "Replace an existing ZIP", default = true },
    },
    validate = function(f)
        local dbs = f:get("databases") or {}
        if #dbs == 0 then return "Choose at least one database." end
    end,
}
if not settings then return end         -- cancelled

local DATABASES = settings.databases or {}
local ONLY_ACTIVE_FILTER = settings.active_filter == true
local MAX_LOGS_PER_CACHE = math.floor(tonumber(settings.max_logs) or 0)
local WITH_CUSTOM = settings.custom_fields ~= false
local OVERWRITE = settings.overwrite ~= false

if #DATABASES == 0 then error("Choose at least one database (--arg databases=...).", 0) end
saved.databases = DATABASES
opensak.settings.save(saved)

local function zip_target()
    local name = (settings.file_name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    name = name:gsub("{date}", os.date("%Y-%m-%d"))
    if name == "" or name:find('[\\/:%*%?"<>|%c]') then
        error("ZIP file name: give a plain file name such as CacheDB.zip "
              .. "(no folder, none of \\ / : * ? \" < > |).", 0)
    end
    if not name:lower():match("%.zip$") then name = name .. ".zip" end
    local folder = (settings.folder or ""):gsub("[\\/]+$", "")
    if folder == "" then folder = opensak.temp_dir() end
    return folder .. "/" .. name
end
local TARGET = zip_target()
-- Checked now rather than after the export, which can take a while.
if not OVERWRITE and opensak.file_exists(TARGET) then
    error(TARGET .. " exists. Tick \"Replace an existing ZIP\" (--arg overwrite=yes) "
          .. "or choose another file name.", 0)
end
-- The ZIP while it is built; moved to TARGET when complete.
local WORK_ZIP = opensak.temp_dir() .. "/cachedb-export-work.zip"

-- Caches per SQL statement (each statement must finish within 60 s).
local BATCH = 2000

-- ── The GSAK schema (what CacheDB reads) ────────────────────────────────────

-- GSAK's database version, as in a database copied from GSAK.
local GSAK_USER_VERSION = 27

local TABLES = {
    { "Caches", [[
  (Code text default '' not null, Name text default '' not null, Distance real default 0.00 not null, PlacedBy text default '' not null, Archived integer default 0 not null,
   Bearing text default '' not null, CacheId text default '1' not null, CacheType text default 'O' not null, Changed text default current_date not null,
   Container text default 'Unknown' not null, County text default '' not null, Country text default '' not null, Degrees real default 0.00 not null,
   Difficulty real default  1.0 not null, DNF integer default  0 not null, DNFDate text default '' not null, Found integer default  0 not null,
   FoundCount integer default  0 not null, FoundByMeDate text default  '' not null, FTF integer default  0 not null, HasCorrected integer default  0 not null,
   HasTravelBug integer default  0 not null, HasUserNote integer default 0 not null, LastFoundDate text default '' not null,
   LastGPXDate text default '' not null, LastLog text default '' not null, LastUserDate text default current_date  not null, Latitude text default '0.0' not null,
   Lock integer default 0 not null,LongHtm integer default 0 not null, Longitude text default '0.0' not null, MacroFlag integer default 0 not null,
   MacroSort text default '' not null, NumberOfLogs integer default 0 not null, OwnerId text default '' not null, OwnerName text default '' not null,
   PlacedDate text default current_date not null, ShortHtm integer default 0 not null, SmartName text default '' not null,SmartOverride integer default 0 not null,
   Source text default '' not null, State text default '' not null, Symbol text default '' not null, TempDisabled integer default 0 not null,
   Terrain real default 1.0 not null, UserData text default '' not null, User2 text default '' not null, User3 text default '' not null,
   User4 text default '' not null, UserFlag integer default 0 not null, UserNoteDate text default  '' not null, UserSort integer default 0 not null,
   Watch integer default 0 not null, IsOwner integer default 0 not null, LatOriginal text default '0.0' not null, LonOriginal text default '0.0' not null,
   Created text default current_date not null, Status text default 'A' not null, Color text default '' not null, ChildLoad integer default 0 not null,
   LinkedTo text default '' not null, GetPolyFlag integer default 0 not null,  Elevation real default 0.0 not null,Resolution text default '' not null,
   GcNote text default '' not null,IsPremium Integer default 0 not null,Guid text default '' not null,FavPoints Integer default 0 not null)]] },
    { "CacheMemo", [[(Code text default "" not null,LongDescription text default "" not null, ShortDescription text default "" not null,
Url text default "" not null,Hints text default "" not null,UserNote text default "" not null,TravelBugs text default "" not null)]] },
    { "Logs", [[(lParent not null,lLogId integer not null, lType, lBy, lDate date, lLat, lLon, lEncoded boolean, lownerid integer, lHasHtml boolean, lIsowner boolean, lTime text)]] },
    { "LogMemo", [[(lParent ,lLogId integer, lText default "")]] },
    { "Waypoints", [[(cParent not null,cCode not null, cPrefix, cName, cType, cLat, cLon, cByuser boolean, cDate date, cFlag boolean, sB1 boolean)]] },
    { "WayMemo", [[(cParent,cCode,cComment default "", cUrl default "")]] },
    { "Attributes", [[(aCode text, aId integer, aInc integer)]] },
    { "Corrected", [[(kCode not null,kBeforeLat , kBeforeLon , kBeforeState, kBeforeCounty, kAfterLat,kAfterLon,kAfterState, kAftercounty, kType text default '' not null)]] },
    { "CacheImages", [[(iCode text default '' not null, iName text default '' not null, iDescription text default '' not null, iGuid text default '' not null, iImage text default '' not null)]] },
    { "LogImages", [[(iCode text default '' not null, iLogid Integer default 0, iName text default '' not null, iDescription text default '' not null, iGuid text default '' not null,iImage text default '' not null)]] },
    -- The definitions of the custom fields, as GSAK keeps its local ones.
    { "CustomLocal", [[(fName text primary key, fType text default 'String' not null, fSequence integer default 0 not null,
   fDefault text default '' not null, fControl text default '' not null, fHeight integer default 0 not null, fExpression text default '' not null)]] },
}
-- Custom (cCode + one column per field) is made per database, from its fields.

-- Unique keys first, so INSERT OR IGNORE drops a duplicate instead of
-- failing the index afterwards.
local UNIQUE_INDEXES = {
    "CREATE UNIQUE INDEX macro.CachesCode on Caches (code)",
    "CREATE UNIQUE INDEX macro.MemoCode on CacheMemo (code)",
    "CREATE UNIQUE INDEX macro.logkey on Logs (lparent,llogid)",
    "CREATE UNIQUE INDEX macro.logParent on LogMemo (lParent,lLogId)",
    "CREATE UNIQUE INDEX macro.waykey on Waypoints (cparent,ccode)",
    "CREATE UNIQUE INDEX macro.wayParent on WayMemo (cParent,cCode)",
    "CREATE UNIQUE INDEX macro.acode on Attributes (aCode,aId)",
    "CREATE UNIQUE INDEX macro.corcode on Corrected (kcode)",
}
-- The rest after the data, which is faster.
local OTHER_INDEXES = {
    "CREATE INDEX macro.CachesSmart on Caches (smartname collate nocase)",
    "CREATE INDEX macro.LatLon_String on Caches (Latitude,Longitude)",
    "CREATE INDEX macro.CacheImagesI1 on CacheImages (iCode)",
    "CREATE INDEX macro.LogImagesI1 on LogImages (iCode,iLogId)",
}

-- ── OpenSAK → GSAK values ───────────────────────────────────────────────────

-- The reverse of GSAK_CACHE_TYPE_MAP in importer/gsak_importer.py. D is
-- GSAK's "Groundspeak Lost and Found Celebration", today's Geocaching HQ
-- Celebration. Custom waypoints (Waypoint, Hotel/POI) become O (Other).
local CACHE_TYPE = [[CASE c.cache_type
    WHEN 'Traditional Cache' THEN 'T'
    WHEN 'Multi-cache' THEN 'M'
    WHEN 'Unknown Cache' THEN 'U'
    WHEN 'Letterbox Hybrid' THEN 'B'
    WHEN 'Webcam Cache' THEN 'W'
    WHEN 'Virtual Cache' THEN 'V'
    WHEN 'Event Cache' THEN 'E'
    WHEN 'Cache In Trash Out Event' THEN 'C'
    WHEN 'Earthcache' THEN 'R'
    WHEN 'Wherigo Cache' THEN 'I'
    WHEN 'Locationless (Reverse) Cache' THEN 'L'
    WHEN 'Benchmark' THEN 'G'
    WHEN 'Lab Cache' THEN 'Q'
    WHEN 'Project A.P.E. Cache' THEN 'A'
    WHEN 'Geocaching HQ Cache' THEN 'H'
    WHEN 'Giga-Event Cache' THEN 'J'
    WHEN 'Geocaching HQ Block Party' THEN 'P'
    WHEN 'Geocaching HQ Celebration' THEN 'D'
    WHEN 'GPS Adventures Maze' THEN 'X'
    WHEN 'Mega-Event Cache' THEN 'Z'
    WHEN 'Community Celebration Event' THEN 'F'
    ELSE CASE
        WHEN c.cache_type LIKE '%mystery%' OR c.cache_type LIKE '%unknown%' THEN 'U'
        WHEN c.cache_type LIKE '%earth%' THEN 'R'
        WHEN c.cache_type LIKE '%multi%' THEN 'M'
        WHEN c.cache_type LIKE '%tradi%' THEN 'T'
        WHEN c.cache_type LIKE '%wherigo%' THEN 'I'
        WHEN c.cache_type LIKE '%letterbox%' THEN 'B'
        WHEN c.cache_type LIKE '%mega%' THEN 'Z'
        WHEN c.cache_type LIKE '%giga%' THEN 'J'
        WHEN c.cache_type LIKE '%event%' THEN 'E'
        ELSE 'O' END
    END]]

-- GSAK's containers are OpenSAK's, except for caches without one: the GSAK
-- importer turns GSAK's "Virtual" (virtual and webcam caches) and
-- "Unknown" (the rest, mostly EarthCaches) into "Not chosen".
local CONTAINER = [[CASE
    WHEN COALESCE(c.container, '') IN ('', 'Not chosen') THEN
        CASE WHEN c.cache_type IN ('Virtual Cache', 'Webcam Cache') THEN 'Virtual' ELSE 'Unknown' END
    ELSE c.container END]]

-- A corrected cache: its user note has both corrected coordinates.
local IS_CORRECTED = "(n.is_corrected = 1 AND n.corrected_lat IS NOT NULL AND n.corrected_lon IS NOT NULL)"

-- GSAK's lLogId is the numeric geocaching.com log id, unique per cache.
-- OpenSAK keeps it as "<code>_<id>" (GSAK import) or "<id>" (GPX import);
-- anything else gets the negative OpenSAK row id, which cannot collide.
local LOG_ID = [[CASE
    WHEN instr(l.log_id, '_') > 0
         AND substr(l.log_id, instr(l.log_id, '_') + 1) <> ''
         AND substr(l.log_id, instr(l.log_id, '_') + 1) NOT GLOB '*[^0-9]*'
        THEN CAST(substr(l.log_id, instr(l.log_id, '_') + 1) AS INTEGER)
    WHEN l.log_id <> '' AND l.log_id NOT GLOB '*[^0-9]*' THEN CAST(l.log_id AS INTEGER)
    ELSE -l.id END]]

-- OpenSAK custom field type → GSAK's fType and column type.
local GSAK_FIELD_TYPE = {
    string = { "String", "text" },
    date = { "Date", "text" },
    integer = { "Integer", "integer" },
    boolean = { "Boolean", "integer" },
    real = { "Decimal", "real" },
}

-- ── Helpers ─────────────────────────────────────────────────────────────────

local function sql(query, params)
    return opensak.sql(query, params)
end

local function scalar(query, params)
    local row = opensak.sql(query, params)[1]
    if not row then return nil end
    for _, v in pairs(row) do return v end
end

local function quote_name(name)
    return '"' .. tostring(name):gsub('"', '""') .. '"'
end

local function quote_text(text)
    return "'" .. tostring(text):gsub("'", "''") .. "'"
end

-- Whether a query works, e.g. whether a table exists.
local function works(query)
    return (pcall(opensak.sql, query))
end

-- A folder name in the ZIP for a database:
-- its name without characters a ZIP entry or a Windows folder can't have,
-- unique ignoring case.
local used_folders = {}
local function folder_name(name, index)
    local folder = name:gsub('[\\/:%*%?"<>|%c]', "_"):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if folder == "" then folder = "Database " .. index end
    local unique, n = folder, 1
    while used_folders[unique:lower()] do
        n = n + 1
        unique = ("%s (%d)"):format(folder, n)
    end
    used_folders[unique:lower()] = true
    return unique
end

-- ── One batch of caches: every table ────────────────────────────────────────

-- Written with {src}. for the source database's schema: main for the
-- active database, the opensak.attach() schema for another one.
-- :lo/:hi select one range of ids of temp.cdb_sel.
local RANGE = "s.id BETWEEN :lo AND :hi"

local STATEMENTS = {
    -- Caches. Coordinates are text, as in GSAK.
    [[INSERT INTO macro.Caches (
        Code, Name, PlacedBy, Archived, CacheType, Changed, Container,
        County, Country, State, Difficulty, Terrain,
        DNF, DNFDate, Found, FoundByMeDate, FTF, FoundCount,
        HasCorrected, HasUserNote, UserNoteDate, LastFoundDate, LastLog, NumberOfLogs,
        Latitude, Longitude, LatOriginal, LonOriginal,
        LongHtm, ShortHtm, OwnerId, OwnerName, PlacedDate, Source,
        Status, TempDisabled, UserFlag, Watch, IsOwner, IsPremium,
        Created, LastGPXDate, LastUserDate, LinkedTo, GcNote, FavPoints)
    SELECT
        c.gc_code, c.name, COALESCE(c.placed_by, c.owner_name, ''), c.archived,
        ]] .. CACHE_TYPE .. [[,
        COALESCE(date(c.last_updated), date('now')),
        ]] .. CONTAINER .. [[,
        COALESCE(c.county, ''), COALESCE(c.country, ''), COALESCE(c.state, ''),
        COALESCE(c.difficulty, 1.0), COALESCE(c.terrain, 1.0),
        c.dnf, COALESCE(date(c.dnf_date), ''),
        c.found, COALESCE(date(c.found_date), ''), c.first_to_find, COALESCE(c.find_count, 0),
        CASE WHEN ]] .. IS_CORRECTED .. [[ THEN 1 ELSE 0 END,
        CASE WHEN COALESCE(n.note, '') <> '' THEN 1 ELSE 0 END,
        CASE WHEN COALESCE(n.note, '') <> '' THEN COALESCE(date(n.updated_at, 'localtime'), '') ELSE '' END,
        COALESCE(date(c.last_found_date), ''), COALESCE(date(c.last_log_date), ''), c.log_count,
        CAST(CASE WHEN ]] .. IS_CORRECTED .. [[ THEN n.corrected_lat ELSE c.latitude END AS TEXT),
        CAST(CASE WHEN ]] .. IS_CORRECTED .. [[ THEN n.corrected_lon ELSE c.longitude END AS TEXT),
        CAST(c.latitude AS TEXT), CAST(c.longitude AS TEXT),
        c.long_desc_html, c.short_desc_html,
        COALESCE(c.owner_id, ''), COALESCE(c.owner_name, ''),
        COALESCE(date(c.hidden_date), ''),
        CASE WHEN c.gc_code LIKE 'GC%' THEN 'GC' ELSE '' END,
        CASE WHEN c.archived THEN 'X' WHEN NOT c.available THEN 'T' ELSE 'A' END,
        CASE WHEN NOT c.archived AND NOT c.available THEN 1 ELSE 0 END,
        c.user_flag, c.watch, c.is_owner, c.premium_only,
        COALESCE(date(c.imported_at, 'localtime'), date('now')),
        COALESCE(date(c.last_gpx_update, 'localtime'), ''),
        COALESCE(date(c.last_user_update, 'localtime'), date('now')),
        COALESCE(c.parent_gc_code, ''), COALESCE(c.gc_note, ''), COALESCE(c.favorite_points, 0)
    FROM temp.cdb_sel s
    JOIN {src}.caches c ON c.id = s.id
    LEFT JOIN {src}.user_notes n ON n.cache_id = c.id
    WHERE ]] .. RANGE,

    -- CacheMemo (hints: GSAK keeps them decoded, as OpenSAK does)
    [[INSERT OR IGNORE INTO macro.CacheMemo (Code, LongDescription, ShortDescription, Url, Hints, UserNote)
    SELECT c.gc_code, COALESCE(c.long_description, ''), COALESCE(c.short_description, ''),
           COALESCE(c.url, ''), COALESCE(c.encoded_hints, ''), COALESCE(n.note, '')
    FROM temp.cdb_sel s
    JOIN {src}.caches c ON c.id = s.id
    LEFT JOIN {src}.user_notes n ON n.cache_id = c.id
    WHERE ]] .. RANGE,

    -- Corrected (GSAK's). OpenSAK has one state/county per cache, so
    -- before and after both get it.
    [[INSERT OR IGNORE INTO macro.Corrected (kCode, kBeforeLat, kBeforeLon, kBeforeState, kBeforeCounty,
                                         kAfterLat, kAfterLon, kAfterState, kAftercounty)
    SELECT c.gc_code, CAST(c.latitude AS TEXT), CAST(c.longitude AS TEXT),
           COALESCE(c.state, ''), COALESCE(c.county, ''),
           CAST(n.corrected_lat AS TEXT), CAST(n.corrected_lon AS TEXT),
           COALESCE(c.state, ''), COALESCE(c.county, '')
    FROM temp.cdb_sel s
    JOIN {src}.caches c ON c.id = s.id
    JOIN {src}.user_notes n ON n.cache_id = c.id
    WHERE ]] .. RANGE .. " AND " .. IS_CORRECTED,

    -- Attributes
    [[INSERT OR IGNORE INTO macro.Attributes (aCode, aId, aInc)
    SELECT c.gc_code, a.attribute_id, CASE WHEN a.is_on THEN 1 ELSE 0 END
    FROM temp.cdb_sel s
    JOIN {src}.caches c ON c.id = s.id
    JOIN {src}.attributes a ON a.cache_id = c.id
    WHERE ]] .. RANGE,
}

-- Logs and LogMemo read the same rows; the inner query numbers them per
-- cache, newest first, for MAX_LOGS_PER_CACHE.
local LOG_ROWS = [[
    SELECT c.gc_code AS code, l.*, ]] .. LOG_ID .. [[ AS gsak_id
    FROM (SELECT l.*, ROW_NUMBER() OVER (PARTITION BY l.cache_id
                                         ORDER BY l.log_date DESC, l.id DESC) AS rn
          FROM temp.cdb_sel s JOIN {src}.logs l ON l.cache_id = s.id
          WHERE ]] .. RANGE .. [[) l
    JOIN {src}.caches c ON c.id = l.cache_id
    WHERE (:max_logs = 0 OR l.rn <= :max_logs)
    ORDER BY l.id]]

STATEMENTS[#STATEMENTS + 1] = [[
    INSERT OR IGNORE INTO macro.Logs (lParent, lLogId, lType, lBy, lDate, lLat, lLon,
                                      lEncoded, lownerid, lHasHtml, lIsowner, lTime)
    SELECT code, gsak_id, COALESCE(log_type, 'Write note'), COALESCE(finder, ''),
           COALESCE(date(log_date), ''),
           COALESCE(CAST(latitude AS TEXT), ''), COALESCE(CAST(longitude AS TEXT), ''),
           CASE WHEN text_encoded THEN 1 ELSE 0 END,
           CASE WHEN finder_id <> '' AND finder_id NOT GLOB '*[^0-9]*'
                THEN CAST(finder_id AS INTEGER) ELSE 0 END,
           0,
           CASE WHEN logged_by_owner THEN 1 ELSE 0 END,
           COALESCE(time(log_date), '')
    FROM (]] .. LOG_ROWS .. ")"

STATEMENTS[#STATEMENTS + 1] = [[
    INSERT OR IGNORE INTO macro.LogMemo (lParent, lLogId, lText)
    SELECT code, gsak_id, COALESCE(text, '') FROM (]] .. LOG_ROWS .. ")"

-- Waypoints and WayMemo: GSAK's cCode is unique per cache. GSAK-imported
-- waypoints keep theirs (wp_code); GPX-imported ones get prefix + the
-- cache code without "GC", as on geocaching.com. A code that repeats on
-- the same cache gets a number appended.
local WP_ROWS = [[
    SELECT c.gc_code AS parent, w.*,
           CASE WHEN w.rn = 1 THEN w.base ELSE w.base || w.rn END AS gsak_code
    FROM (SELECT w.*, ROW_NUMBER() OVER (PARTITION BY w.cache_id, w.base ORDER BY w.id) AS rn
          FROM (SELECT w.*, COALESCE(NULLIF(w.wp_code, ''),
                                     COALESCE(w.prefix, '') || substr(c2.gc_code, 3)) AS base
                FROM temp.cdb_sel s
                JOIN {src}.waypoints w ON w.cache_id = s.id
                JOIN {src}.caches c2 ON c2.id = w.cache_id
                WHERE ]] .. RANGE .. [[) w) w
    JOIN {src}.caches c ON c.id = w.cache_id
    ORDER BY w.id]]

STATEMENTS[#STATEMENTS + 1] = [[
    INSERT OR IGNORE INTO macro.Waypoints (cParent, cCode, cPrefix, cName, cType, cLat, cLon,
                                           cByuser, cDate, cFlag, sB1)
    SELECT parent, gsak_code, COALESCE(prefix, ''),
           COALESCE(NULLIF(name, ''), description, ''), COALESCE(NULLIF(wp_type, ''), 'Reference Point'),
           COALESCE(CAST(latitude AS TEXT), '0.0'), COALESCE(CAST(longitude AS TEXT), '0.0'),
           CASE WHEN created_by_user THEN 1 ELSE 0 END,
           COALESCE(date(wp_date), ''),
           CASE WHEN wp_flag THEN 1 ELSE 0 END,
           0
    FROM (]] .. WP_ROWS .. ")"

STATEMENTS[#STATEMENTS + 1] = [[
    INSERT OR IGNORE INTO macro.WayMemo (cParent, cCode, cComment, cUrl)
    SELECT parent, gsak_code, COALESCE(comment, ''), COALESCE(url, '') FROM (]] .. WP_ROWS .. ")"

-- ── Custom fields ───────────────────────────────────────────────────────────

-- The custom fields of the source database that have a column, in order:
-- { name, type, default } from its companion database (schema *comp*).
local function custom_fields_of(comp)
    if not comp or not works("SELECT 1 FROM " .. comp .. ".custom_fields LIMIT 1")
            or not works("SELECT 1 FROM " .. comp .. ".custom_values LIMIT 1") then
        return {}
    end
    local columns = {}
    for _, c in ipairs(opensak.columns(comp .. ".custom_values")) do
        columns[c.name:lower()] = true
    end
    local fields = {}
    for _, f in ipairs(sql("SELECT name, type, position, default_value, expression, control, height "
            .. "FROM " .. comp .. ".custom_fields WHERE orphaned = 0 ORDER BY position, name")) do
        if columns[f.name:lower()] and GSAK_FIELD_TYPE[f.type] then
            fields[#fields + 1] = f
        end
    end
    return fields
end

-- The field's default as an SQL value of its GSAK column.
local function default_sql(f)
    local column_type = GSAK_FIELD_TYPE[f.type][2]
    if column_type == "text" then return quote_text(f.default_value or "") end
    local n = tonumber(f.default_value)
    if f.type == "boolean" and f.default_value then
        local v = tostring(f.default_value):lower()
        n = (v == "1" or v == "true" or v == "yes" or v == "-1") and 1 or 0
    end
    return tostring(n or 0)
end

-- Custom: one row per cache, as in GSAK (which adds the row with every
-- cache), and one column per field, with the field's default for a cache
-- nobody set. Created also without fields: GSAK's CachesAll view joins it.
-- Returns the statement for one batch.
local function create_custom(fields, comp)
    local cols, defs, selects = { "cCode" }, { "cCode text primary key default '' not null" }, { "c.gc_code" }
    for _, f in ipairs(fields) do
        local q = quote_name(f.name)
        local d = default_sql(f)
        cols[#cols + 1] = q
        defs[#defs + 1] = ("%s %s default %s"):format(q, GSAK_FIELD_TYPE[f.type][2], d)
        selects[#selects + 1] = ("COALESCE(v.%s, %s)"):format(q, d)
        sql("INSERT INTO macro.CustomLocal (fName, fType, fSequence, fDefault, fControl, fHeight, fExpression) "
            .. "VALUES (?, ?, ?, ?, ?, ?, ?)",
            { f.name, GSAK_FIELD_TYPE[f.type][1], math.floor(tonumber(f.position) or 0),
              f.default_value or "", f.control or "", math.floor(tonumber(f.height) or 0),
              f.expression or "" })
    end
    sql("CREATE TABLE macro.Custom (" .. table.concat(defs, ", ") .. ")")
    local values = #fields > 0
        and " LEFT JOIN " .. comp .. ".custom_values v ON v.gc_code = c.gc_code" or ""
    return "INSERT OR IGNORE INTO macro.Custom (" .. table.concat(cols, ", ") .. ") SELECT "
        .. table.concat(selects, ", ")
        .. " FROM temp.cdb_sel s JOIN {src}.caches c ON c.id = s.id" .. values
        .. " WHERE " .. RANGE
end

-- GSAK's views. CacheDB reads a cache's logs from LogsAll (without it the
-- cache details don't open); the other two are there as in every GSAK
-- database.
local VIEWS = {
    { "CachesAll", "select *,Caches.rowid as rowid from Caches left join cachememo on Caches.code = cachememo.code left join custom on Caches.code = custom.ccode" },
    { "LogsAll", "select *,logs.rowid as rowid from logs left join logmemo on logs.lparent = logmemo.lparent and logs.llogid = logmemo.llogid" },
    { "WayAll", "select *,waypoints.rowid as rowid from Waypoints left join waymemo on waypoints.cparent = waymemo.cparent and waypoints.ccode = waymemo.ccode" },
}

-- ── The work database ───────────────────────────────────────────────────────

-- opensak.maintenance.compact() (OpenSAK #1413) can VACUUM the macro's own
-- database; SQL VACUUM is refused to macros. Without it the work file only
-- grows (see the README). (OpenSAK's functions are Python objects, whose
-- Lua type is userdata, so only their presence is checked.)
local CAN_COMPACT = opensak.maintenance ~= nil and opensak.maintenance.compact ~= nil
local compact_problems = {}

-- Drops the export's tables and views from the macro's database and, where
-- OpenSAK can, compacts it: the next database then starts in an empty file,
-- goes into the ZIP at its own size, and no free page keeps data of the
-- previous one. Compacting an emptied file is quick.
local function clear_work_db()
    for _, v in ipairs(VIEWS) do sql("DROP VIEW IF EXISTS macro." .. v[1]) end
    for i = #TABLES, 1, -1 do sql("DROP TABLE IF EXISTS macro." .. TABLES[i][1]) end
    sql("DROP TABLE IF EXISTS macro.Custom")
    if not CAN_COMPACT then return end
    -- force: compact also below OpenSAK's 10 MB / 5 % thresholds, so no
    -- free page is left over.
    local r = opensak.maintenance.compact("macro", { force = true })
    local m = r and r.macro
    if m and m.status ~= "done" then
        compact_problems[#compact_problems + 1] = m.status .. (m.error and (": " .. m.error) or "")
    end
end

-- ── One database ────────────────────────────────────────────────────────────

-- The caches to export, by OpenSAK id: temp.cdb_sel(id).
local function select_caches(src, only_filter)
    sql("CREATE TEMP TABLE IF NOT EXISTS cdb_sel (id INTEGER PRIMARY KEY)")
    sql("DELETE FROM temp.cdb_sel")
    if not only_filter then
        sql("INSERT INTO temp.cdb_sel (id) SELECT id FROM " .. src .. ".caches")
        return
    end
    local codes = opensak.codes()
    local chunk = 500
    for first = 1, #codes, chunk do
        local params, marks = {}, {}
        for i = first, math.min(first + chunk - 1, #codes) do
            params[#params + 1] = codes[i]
            marks[#marks + 1] = "?"
        end
        sql("INSERT OR IGNORE INTO temp.cdb_sel (id) SELECT id FROM " .. src
            .. ".caches WHERE gc_code IN (" .. table.concat(marks, ",") .. ")", params)
    end
end

-- Writes database *name* (the index-th of the ZIP) into the macro's
-- database, emptied by clear_work_db() before. Returns the row counts, or
-- nil when cancelled.
local function export_database(name, index, p)
    local src, comp = "main", "companion"
    if name ~= ACTIVE then
        src = opensak.attach(name, "cdb_src")
        comp = src .. "_companion"
    end

    for _, t in ipairs(TABLES) do sql("CREATE TABLE macro." .. t[1] .. " " .. t[2]) end
    for _, q in ipairs(UNIQUE_INDEXES) do sql(q) end
    sql("PRAGMA macro.user_version = " .. GSAK_USER_VERSION)

    local statements = {}
    for _, q in ipairs(STATEMENTS) do statements[#statements + 1] = q end
    local fields = WITH_CUSTOM and custom_fields_of(comp) or {}
    statements[#statements + 1] = create_custom(fields, comp)
    for i, q in ipairs(statements) do statements[i] = q:gsub("{src}%.", src .. ".") end

    select_caches(src, ONLY_ACTIVE_FILTER and name == ACTIVE)
    local total = scalar("SELECT COUNT(*) FROM temp.cdb_sel") or 0
    local cancelled = false
    if total > 0 then
        local lo_id = scalar("SELECT MIN(id) FROM temp.cdb_sel")
        local hi_id = scalar("SELECT MAX(id) FROM temp.cdb_sel")
        local done = 0
        for lo = lo_id, hi_id, BATCH do
            local params = { lo = lo, hi = lo + BATCH - 1, max_logs = MAX_LOGS_PER_CACHE }
            done = done + (scalar("SELECT COUNT(*) FROM temp.cdb_sel WHERE id BETWEEN :lo AND :hi",
                                  { lo = params.lo, hi = params.hi }) or 0)
            if not p:update(index - 1, ("%s: caches %d of %d"):format(name, done, total)) then
                cancelled = true
                break
            end
            for _, q in ipairs(statements) do
                -- Each statement uses only the names it has.
                local used = {}
                for key in pairs(params) do
                    if q:find(":" .. key, 1, true) then used[key] = params[key] end
                end
                sql(q, used)
            end
        end
    end
    for _, q in ipairs(OTHER_INDEXES) do sql(q) end
    for _, v in ipairs(VIEWS) do sql("CREATE VIEW macro." .. v[1] .. " as " .. v[2]) end
    sql("DROP TABLE IF EXISTS temp.cdb_sel")
    if src ~= "main" then opensak.detach(src) end
    if cancelled then return nil end

    local counts = { selected = total, custom_fields = #fields }
    for _, t in ipairs({ "Caches", "CacheMemo", "Corrected", "Attributes", "Logs", "LogMemo",
                         "Waypoints", "WayMemo" }) do
        counts[t] = scalar("SELECT COUNT(*) FROM macro." .. t)
    end
    counts.Custom = scalar("SELECT COUNT(*) FROM macro.Custom")
    return counts
end

-- ── Run ─────────────────────────────────────────────────────────────────────

local started = os.time()
local db = opensak.macro_db()
local p = opensak.progress("Export to CacheDB", #DATABASES)
local reports = {}
-- Also empties what an earlier run, cancelled or failed, left behind.
-- (No opensak.transaction() in this macro: compact() is refused inside one.)
clear_work_db()
for index, name in ipairs(DATABASES) do
    local counts = export_database(name, index, p)
    if not counts then
        p:close()
        clear_work_db()
        print("Cancelled: no ZIP written. Run the macro again.")
        return
    end
    local folder = folder_name(name, index)
    -- The first database starts a new work ZIP, the others are added to it.
    opensak.zip_files(WORK_ZIP, { { path = db, name = folder .. "/sqlite.db3" } },
                      { overwrite = index == 1, append = index > 1 })
    reports[#reports + 1] = { name = name, folder = folder, counts = counts }
    -- Compacted after each database, so the work file doesn't stay at the
    -- size of the largest one (nor between runs).
    clear_work_db()
end
p:close()

local zip = opensak.move_file(WORK_ZIP, TARGET,
                              { if_exists = OVERWRITE and "overwrite" or "skip" })
if not zip then
    error(TARGET .. " exists and \"Replace an existing ZIP\" is off; the new ZIP is "
          .. WORK_ZIP, 0)
end

-- ── Report ──────────────────────────────────────────────────────────────────

print(("Wrote %s in %d s:"):format(zip, os.time() - started))
for _, r in ipairs(reports) do
    local c = r.counts
    print(("  %s/sqlite.db3  (from database %s)"):format(r.folder, r.name))
    for _, t in ipairs({ "Caches", "CacheMemo", "Corrected", "Attributes", "Logs", "LogMemo",
                         "Waypoints", "WayMemo" }) do
        print(("    %-10s %8d"):format(t, c[t]))
    end
    if c.custom_fields > 0 then
        print(("    %-10s %8d  (%d fields)"):format("Custom", c.Custom, c.custom_fields))
    end
    if c.Caches ~= c.selected then
        print(("    Warning: %d caches selected, %d written."):format(c.selected, c.Caches))
    end
    if c.Logs ~= c.LogMemo or c.Waypoints ~= c.WayMemo then
        print("    Warning: Logs/LogMemo or Waypoints/WayMemo row counts differ.")
    end
end
if not CAN_COMPACT then
    print("Note: this OpenSAK can't compact the macro's database (opensak.maintenance), "
          .. "so cachedb-export.db3 keeps the size of the largest database exported. "
          .. "See the README.")
elseif #compact_problems > 0 then
    print("Warning: compacting cachedb-export.db3 didn't work ("
          .. table.concat(compact_problems, "; ") .. "); a database after a larger one "
          .. "may be in the ZIP at the larger size.")
end
print("Copy the ZIP to the phone and import it in CacheDB.")
print("Beta version: please check the caches in CacheDB and report problems.")
