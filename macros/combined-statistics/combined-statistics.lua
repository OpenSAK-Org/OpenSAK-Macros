-- OpenSAK Macro
-- Name: Combined statistics
-- Author: FriedrGo
-- Version: 0.13
-- Requires-API: 4
-- Description: Write one HTML page with statistics of your finds and of the caches you own
-- Permissions: open
-- Headless: yes
--
-- How it works:
-- Combines finds and owned statistics in one page with
-- two groups of tabs, "Found" and "Owned", each with the tabs Statistics, Maps
-- and Banners (CSS only, no JavaScript). Each group reads its own database
-- (FOUND_DATABASE and PLACED_DATABASE) and nothing is mixed between them,
-- except for "Caching karma", which compares the two. The
-- helpers in step 1 are shared by both parts. The page is written to
-- combined_statistics.html in OpenSAK's temp folder and opened in your browser.
-- If one database has nothing to report, its tabs show a short note and the
-- other group is still written. No data is changed.
-- A progress window shows how far the macro is. Cancel in it stops the macro
-- after the current step; a page from an earlier run is then left as it was.
--
-- The specifics:
-- The coding is tweaked to respect the pecularities of the 'owner' of the sample
-- database. Please have a look into the description in the example folder and 
-- adapt the settings to your own data.
--
-- Known limitations:
-- - Please see this macro as a proof of concept. It is not polished and may contain bugs.
--   And most of all see it as a starting point for your own statistics page, 
--   which you can adapt to your needs.
-- - The page is not translated, so the headings and labels are in English.
-- - The page is not tested in all browsers. It works in Firefox, Chrome and Edge.
-- - The page is not responsive, so it is best viewed on a desktop or laptop. 
-- - The page cannot be used on geocaching.com (e.g. pasted into your profile):
--   the profile editor removes the charts, maps and the stylesheet.
-- - Maps use OpenSAK's boundary data (the outlines of Update location), which
--   is not yet stable. Without it the maps are a short note, and county
--   outlines are downloaded per country on first use.
-- - Region names are matched to the outlines ignoring case, accents and
--   punctuation. Names of countries and states of your finds that match no
--   region are listed at the end of the Maps tab of your finds.
-- - Finds: only caches in the database with a found date are counted.
-- - Finds are ordered by FOUND_SORTFIELD, which decides the milestones and the
--   distance travelled. With nil: by found date, then by the import order of
--   their "Found it" log.
-- - Owned: your caches are the ones OpenSAK marks as yours (the account in
--   Settings). For caches of another account, set OWNER.
-- - Owned: finds received are counted from the logs in the database, so finds
--   per month, finders and log records are only complete if all logs were
--   imported. The number of finds of a cache is its find count from the import
--   where known, else the number of its find logs.
-- - Owned: OpenSAK does not store when a cache was archived, so the lifetime of
--   an archived cache ends at its latest log. Events are left out of the
--   lifetimes and of "found most often".
-- - Owned: finders are told apart by their geocaching.com id where the logs
--   have it, else by name.

-- ── Settings you can change ──────────────────────────────────────────────
-- What the report covers and how it looks. Both parts of the page read these
-- values, so a change here is all that is needed to adapt the macro.
--
-- User fields: the number of a user data field (1 to 4) or the name of a custom
-- field; nil = not used
local HOME_FIELD = 2                 -- user data: name of the user location that 
                                     -- was home for a find
local SKIP_FIELD = 3                 -- user data: "X" = left out of the distance 
                                     -- travelled and location records
local PLACED_DATE_FIELD = 4          -- user data: date placed (YYYY-MM-DD), used 
                                     -- instead of the hidden date
local BANNER_FIELD = "BannerUrl"     -- custom field: web address of the banner image,
                                     -- or an image file in the folder of the page
--
-- Finds
local FOUND_DATABASE = 'Found'       -- nil = the active database
local FOUND_SORTFIELD = "user_sort"  -- order of the finds; nil = found date, then 
                                     -- order of the logs
local HOME = nil                     -- e.g. { lat = 47.3769, lon = 8.5417 }; 
                                     -- nil = the active centre point
local COUNTRY = nil                  -- whose states are counted; 
                                     -- nil = the country with the most finds
local COUNTY_COUNTRY = "Germany"     -- country of the county map, named as in the cache data
local MILESTONE_STEP = nil           -- e.g. 500; nil = chosen from the number of finds
local MAIN_TYPES = 4                 -- cache types shown on their own in "Finds per year"
local ELEVATION_FINDS = 5            -- highest and lowest finds listed under "Elevation"
local TOP_FAVOURITES = 20            -- finds listed under "Most favourite points"
--
-- Owned caches
local PLACED_DATABASE = 'Placed'     -- nil = the active database
local OWNER = "DemoCacher"           -- e.g. "MyTeamName"; 
                                     -- nil = your account in Settings
local OWNED_COUNTY = "Berlin Mitte"   -- county with its own dot map
local MIN_FINDS = 10                 -- finds a cache needs for "Most favourites per find"
local TOP_FINDERS = 20               -- finders listed in "Top finders"
local OWNED_COLOR = "#1e8449"        -- colour of the owned part, "#rrggbb"
local OWNED_COLOR_DARK = "#3fae6c"   -- its links, charts and maps when the browser 
                                     -- uses the dark theme
--
-- Page. The file is in OpenSAK's temp folder, where a macro may write and open
-- files without asking; every run replaces it.
local FILE = opensak.temp_dir() .. "/combined_statistics.html"
local OPEN = true                    -- open the page in the browser when done
local TIMESTAMPS = false             -- print a timestamp to the macro log after each statistic

-- Page styles, added after OpenSAK's built-in stylesheet. The charts and maps
-- take their colours from the --chart-color variables, so the light and the dark
-- theme and the owned part only need other values for these.
local CSS = [[
:root { --bg: #fcfcfb; --fg: #0b0b0b; --muted: #52514e; --line: #e4e3df;
        --accent: #2a78d6; --chart-color: #2a78d6; color-scheme: light;
        --chart-color-2: #eb6834; --chart-color-3: #1baf7a; --chart-color-4: #eda100; --chart-color-5: #e87ba4; --chart-color-6: #008300; --chart-color-7: #6250d6; --chart-color-8: #e34948; }
@media (prefers-color-scheme: dark) {
  :root { --bg: #1a1a19; --fg: #f0efec; --muted: #c3c2b7; --line: #3a3a37;
          --accent: #3987e5; --chart-color: #3987e5; color-scheme: dark;
          --chart-color-2: #d95926; --chart-color-3: #199e70; --chart-color-4: #c98500; --chart-color-5: #d55181; --chart-color-6: #008300; --chart-color-7: #9085e9; --chart-color-8: #e66767; }
}
body { background: var(--bg); color: var(--fg); margin: 0 auto; max-width: 960px;
       padding: 24px 16px; font: 15px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
h1 { margin: 0 0 4px; font-size: 26px; }
h2 { margin: 36px 0 8px; font-size: 18px; }
p.sub { color: var(--muted); margin: 0 0 20px; }
a { color: var(--accent); }
.tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(140px, 1fr)); gap: 12px; }
.tile { border: 1px solid var(--line); border-radius: 8px; padding: 12px; }
.tile .value { font-size: 24px; font-weight: 600; font-variant-numeric: tabular-nums; }
.tile .label { color: var(--muted); font-size: 13px; }
.columns { display: grid; grid-template-columns: repeat(auto-fit, minmax(420px, 1fr)); gap: 24px; }
.table { overflow-x: auto; }
table { border-collapse: collapse; font-variant-numeric: tabular-nums; margin-top: 8px; font-size: 12px; }
th, td { padding: 1px 10px; border-bottom: none; text-align: left; }
table[style] th, table[style] td { padding: 3px 10px; }   /* matrices (html.matrix): keep the old spacing */
th { color: var(--muted); font-weight: 600; }
td.num, th.num { text-align: right; }
.records td:nth-child(1), .records td:nth-child(3), .records td:nth-child(4) { white-space: nowrap; }   /* records table: record, code and name on one line */
.records td { vertical-align: top; }   /* records table: text at the top of each cell */
.elevations th, .elevations td { white-space: nowrap; }   /* elevation table: only the name breaks */
.elevations td:nth-child(4) { white-space: normal; }
.elevations td { vertical-align: top; }
.per-cache th, .per-cache td { white-space: nowrap; }   /* finds and favourites per cache: one line per cache */
.banners img { height: 70px; width: auto; margin: 2px; }   /* banners: all 70px high */
svg { display: block; margin: 8px 0; }
footer { margin-top: 40px; color: var(--muted); font-size: 13px; }
/* Owned part: its own colour; disabled caches amber, archived ones grey */
.owned { --accent: ]] .. OWNED_COLOR .. [[; --chart-color: ]] .. OWNED_COLOR .. [[;
         --chart-color-2: #eda100; --chart-color-3: #8c8b85; }
@media (prefers-color-scheme: dark) {
  .owned { --accent: ]] .. OWNED_COLOR_DARK .. [[; --chart-color: ]] .. OWNED_COLOR_DARK .. [[; }
}
/* Tabs: hidden radio buttons, a bar of labels in two rows, and one panel per
   tab. The rules added in step 4 show the panel of the
   chosen button and mark its labels. */
html { scrollbar-gutter: stable; }   /* no sideways jump between long and short tabs */
.tabs > input { position: fixed; top: 0; left: 0; opacity: 0; pointer-events: none; }
.tabbar { display: grid; grid-template-columns: repeat(6, 1fr); position: sticky; top: 0; z-index: 1;
          margin: 16px 0 20px; background: var(--bg); border: 1px solid var(--line); border-width: 1px 0 0 1px; }
.tabbar label { padding: 6px 4px; text-align: center; cursor: pointer; overflow-wrap: anywhere;
                border: 1px solid var(--line); border-width: 0 1px 1px 0; }
.tabbar label.group { grid-column: span 3; font-weight: 600; }
.tabbar label:hover { color: var(--accent); }
.panel { display: none; }
.panel > p.sub + h2 { margin-top: 24px; }
]]

-- Short names for the parts of the API used most.
local stats, chart, html, date, text = opensak.stats, opensak.chart, opensak.html, opensak.date, opensak.text

-- ── 1. Helpers shared by both parts ──────────────────────────────────────
-- Used by the finds and the owned caches alike, so both parts count, compare and
-- draw in the same way.
--
-- Keys and headings of the tables by month and by day. The keys are text with a
-- leading zero because they are cut out of "YYYY-MM-DD" dates.
local MM = { "01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11", "12" }
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local DD, DAYS = {}, {}                                   -- "01".."31" and "1".."31"
for d = 1, 31 do DD[d], DAYS[d] = string.format("%02d", d), tostring(d) end
local STEPS = { 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5 }       -- difficulty and terrain

-- The progress window. GROUP_STEPS is the number of timed() calls in find_part()
-- and owned_part(): change it when you add or remove one. The extra step is
-- writing the page.
local GROUP_STEPS = { found = 33, owned = 29 }
local PROGRESS_EVERY = 500           -- rows read between two updates of the window
local progress = opensak.progress("Combined statistics", GROUP_STEPS.found + GROUP_STEPS.owned + 1)
local progress_step = 0              -- steps done so far

-- Shows *label* and the steps done in the progress window. Ends the macro if the
-- user has pressed Cancel, so it must not be called once the page is written.
local function show_progress(label)
    if not progress:update(progress_step, label) then
        progress:close()
        print("Cancelled. No page was written.")
        opensak.exit()
    end
end

-- For loops that read many rows: shows *label* with the number *n* of rows read
-- so far, on every PROGRESS_EVERY-th row. %d in *label* is replaced by *n*.
local function show_rows(label, n)
    if n % PROGRESS_EVERY == 0 then show_progress(string.format(label, n)) end
end

-- With TIMESTAMPS: prints the time of day, the seconds since the previous
-- timestamp and *label* to the macro log. The seconds come from os.clock() (CPU
-- time), so they are approximate; os.date has only whole seconds.
local last_clock = os.clock()
local function log_time(label)
    if TIMESTAMPS then
        local now = os.clock()
        print(string.format("%s  +%.2f s  %s", os.date("%H:%M:%S"), now - last_clock, label))
        last_clock = now
    end
end

-- Marks the step *label* as done: logs its time and moves the progress bar on.
-- Returns *value* unchanged, so a statistic can be wrapped where it is built: Lua
-- works out the argument first, so this runs after the statistic is done.
local function timed(label, value)
    log_time(label)
    progress_step = progress_step + 1
    show_progress(label)
    return value
end

-- Text compared without case and outer spaces (also right for ä, ö, ü).
-- *s* is the text or nil. Returns the text to compare; nil gives "".
local function norm(s) return text.lower(text.trim(s or "")) end

-- The rows whose *field* is *value*, compared with norm(). Returns a new list in
-- the same order; rows without the field are left out.
local function where(rows, field, value)
    local out, want = {}, norm(value)
    for _, r in ipairs(rows) do
        if r[field] and norm(r[field]) == want then out[#out + 1] = r end
    end
    return out
end

-- The text in user data field *number* (1 to 4) of cache *c*. Returns "" when the
-- field is empty or *number* is nil (the setting is not used), so callers can
-- compare the result without a check for nil.
local function user_text(c, number) return number and c.user_data[number] or "" end

-- Number of rows per value of *field*. Returns a table value → count; a value that
-- does not occur is nil, not 0.
local function counts(rows, field)
    local n = {}
    for _, g in ipairs(stats.group(rows, field)) do n[g.key] = g.count end
    return n
end

-- Table of *row_field* by month ("01".."12" in *month_field*). With
-- *by_day*, *row_field* holds the day of the month ("01".."31"). *color* is
-- the shading; nil = the default. Returns the table as HTML.
local function month_matrix(rows, row_field, month_field, by_day, color)
    local m = stats.pivot(rows, row_field, month_field, { rows = by_day and DD or nil, cols = MM })
    -- Counted by key; only now replaced by the headings to show.
    m.cols = MONTHS
    if by_day then m.rows = DAYS end
    return html.matrix(m, { totals = true, color = color })
end

-- Number of *rows* per difficulty × terrain, always with all 9 × 9 steps. Returns
-- a matrix for html.matrix; its .filled is the number of combinations that occur.
local function dt_matrix(rows)
    return stats.pivot(rows, "difficulty", "terrain", { rows = STEPS, cols = STEPS })
end

-- Chart of the total number of rows at the end of each month. *field* is the date
-- field, *width* the width in pixels. Returns the chart as SVG. Months without a
-- row are filled in, otherwise the time axis would be shortened there.
local function total_chart(rows, field, width)
    local months = #rows > 0 and stats.running(stats.fill(stats.group(rows, field, { period = "month" }))) or {}
    return chart.line(months, { y = "total", area = true, width = width })
end

-- Chart of the number of rows per weekday of the date in *field*. Returns the
-- chart as SVG.
local function weekday_chart(rows, field)
    return chart.bar(stats.group(rows, field, { period = "weekday" }), { width = 440 })
end

-- Banners section: the images of the custom field BANNER_FIELD, each once, oldest
-- *date_field* first; each links to its cache and shows its name and, after
-- *verb*, that date on hover. The field holds the src part of the image tag,
-- e.g. src="https://…/b.jpg", or only the address. The name of an image file, e.g.
-- b.jpg or banners/b.jpg, is looked up from the folder of the page (see FILE).
-- Returns the section as HTML, or a short note if there are no banners.
local IMAGE_ENDINGS = { jpg = true, jpeg = true, png = true, gif = true, webp = true, svg = true }
local function banner_section(rows, date_field, verb)
    local banners, seen = {}, {}
    for _, c in ipairs(stats.sort(rows, date_field)) do
        local value = BANNER_FIELD and c.custom and c.custom[BANNER_FIELD]
        local url = type(value) == "string"
            and (value:match([=[src%s*=%s*["']([^"']+)["']]=]) or text.trim(value)) or ""
        -- An address without "https:" would be looked up as a file, because the page
        -- is opened from disk. Anything that is neither a web address nor the name of
        -- an image file (no ":" in it, and a known ending) is left out.
        if url:match("^//") then url = "https:" .. url end
        local ending = not url:find(":", 1, true) and url:match("%.(%w+)$")
        local is_file = ending and IMAGE_ENDINGS[ending:lower()]
        if (url:match("^https?://") or is_file) and not seen[url] then
            seen[url] = true
            local tip = (c.name or c.code) .. (c[date_field] and (" – " .. verb .. " " .. c[date_field]) or "")
            banners[#banners + 1] = string.format('<a href="%s"><img src="%s" alt="%s" title="%s"></a>',
                html.escape(c.url or url), html.escape(url), html.escape(c.code), html.escape(tip))
        end
    end
    if #banners == 0 then
        return BANNER_FIELD and "<p>No banners in the custom field " .. html.escape(BANNER_FIELD) .. ".</p>"
            or "<p>No custom field for banners is set.</p>"
    end
    return '<h2>Banners</h2><div class="banners">' .. table.concat(banners, " ") .. "</div>"
end

-- A list of records about *rows*. Returns an object with these methods (called
-- with a dot):
--   add(label, value, c)           add a record; c is its cache, if any
--   extreme(field, largest, keep)  returns the row with the largest (or smallest)
--                                  value of a field, among those keep() allows;
--                                  nil if there is none. Ties: the first row
--   positions()                    add northernmost … lowest
--   busiest_day(dated, field)      add the day with the most finds, counted from
--                                  the date *field* of the rows *dated*; ties: the
--                                  earliest day
--   html()                         returns the records as a table
local function new_records(rows)
    local list, rec = {}, {}
    function rec.add(label, value, c)
        list[#list + 1] = { record = label, value = value,
                            code = c and c.code, name = c and c.name, url = c and c.url }
    end
    function rec.extreme(field, largest, keep)
        local best
        for _, c in ipairs(rows) do
            local v = c[field]
            if v ~= nil and (not keep or keep(c))
                and (not best or (largest and v > best[field]) or (not largest and v < best[field])) then
                best = c
            end
        end
        return best
    end
    function rec.positions()
        for _, p in ipairs{ { "Northernmost", "lat", true }, { "Southernmost", "lat", false },
                            { "Easternmost", "lon", true }, { "Westernmost", "lon", false } } do
            local c = rec.extreme(p[2], p[3])
            if c then rec.add(p[1], opensak.coords.format(c.lat, c.lon), c) end
        end
        for _, p in ipairs{ { "Highest", true }, { "Lowest", false } } do
            local c = rec.extreme("elevation", p[2])
            if c then rec.add(p[1], string.format("%.0f m", c.elevation), c) end
        end
    end
    function rec.busiest_day(dated, field)
        local best = stats.sort(stats.group(dated, field), "-count", "key")[1]
        if best then rec.add("Day with the most finds", best.count .. " on " .. best.key) end
    end
    function rec.html()
        return '<div class="records">' .. html.table(list, {
            columns = { { "record", "Record" }, { "value", "Value" }, { "code", "Code" }, { "name", "Name" } },
            link = { code = "url" } }) .. "</div>"
    end
    return rec
end

-- ── 2. Finds ─────────────────────────────────────────────────────────────
-- Collects the finds, adds the values the report needs to each of them, and builds
-- the "Found" tabs. *db_name* is the database name shown on the page.
-- Returns the HTML parts of each tab ({ statistics =, maps =, banners = }, each a
-- list), the subtitle and a line for the macro log.
-- Without finds: nil and the reason.
local function find_part(db_name)
    -- The finds. Only the fields used below are loaded, which is faster. With
    -- FOUND_SORTFIELD = nil the list of fields simply ends one entry earlier.
    local finds = {}
    show_progress("Found: reading finds")
    for c in opensak.caches{
        found = true, database = FOUND_DATABASE,
        fields = { "name", "type", "difficulty", "terrain", "found_date", "hidden", "url",
                   "lat", "lon", "country", "state", "county", "user_data", "container",
                   "elevation", "favorite_points", "custom", FOUND_SORTFIELD },
    } do
        if c.found_date then
            finds[#finds + 1] = c
            show_rows("Found: %d finds read", #finds)
        end
    end
    if #finds == 0 then
        return nil, "No found caches with a found date in " .. db_name .. "."
    end

    -- The order matters: it decides the milestones and which find was the previous
    -- one for the distance travelled.
    if FOUND_SORTFIELD then
        finds = stats.sort(finds, FOUND_SORTFIELD)
    else
        -- Finds on the same day: in the import order of their "Found it" log.
        local log_row = {}
        for _, r in ipairs(opensak.sql([[
            SELECT c.gc_code AS code, MIN(l.id) AS log_row
            FROM caches c JOIN logs l ON l.cache_id = c.id
            WHERE c.found AND l.log_type IN ('Found it', 'Attended', 'Webcam Photo Taken')
              AND date(l.log_date) = date(c.found_date)
            GROUP BY c.id]], nil, { database = FOUND_DATABASE })) do
            log_row[r.code] = r.log_row
        end
        for _, c in ipairs(finds) do c.log_row = log_row[c.code] end
        finds = stats.sort(finds, "found_date", "log_row", "code")
    end
    timed("Found: " .. #finds .. " finds loaded and sorted")

    -- Bands of a number, e.g. "5–10 km". *limits* are the upper limits in rising
    -- order (a limit itself belongs to the next band), *unit* is written after the
    -- numbers, and *below* is the name of the band for numbers under 0, if there
    -- can be any. Returns two functions: value → band name, and one that counts the
    -- finds per band of *field* as rows { key =, count = }, empty bands included.
    local function bands(limits, unit, below)
        local function name_of(v)
            if below and v < 0 then return below end
            local low = 0
            for _, b in ipairs(limits) do
                if v < b then return string.format("%d–%d %s", low, b, unit) end
                low = b
            end
            return "≥ " .. low .. " " .. unit
        end
        local function count(field)
            local n, rows = counts(finds, field), {}
            if below then rows[1] = { key = below, count = n[below] or 0 } end
            -- The lower limit of a band lies in it, so it gives the name of the band.
            for _, low in ipairs({ 0, table.unpack(limits) }) do
                local key = name_of(low)
                rows[#rows + 1] = { key = key, count = n[key] or 0 }
            end
            return rows
        end
        return name_of, count
    end
    local distance_band, count_distances = bands({ 1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000 }, "km")
    local age_band, count_ages = bands({ 1, 30, 180, 365, 730, 1826, 3652 }, "days")
    local elevation_band, count_elevations = bands(
        { 10, 20, 50, 100, 200, 500, 1000, 2000, 3000, 4000, 5000 }, "m", "below 0 m")

    -- Distance and direction from home are measured from the user location named
    -- in HOME_FIELD (Settings → User locations). Empty or no such location:
    -- "★ Home" from the settings, else HOME, else the active centre point,
    -- else the middle of your finds.
    local center = opensak.center()
    local home = HOME or (center.lat and center.lon and { lat = center.lat, lon = center.lon })
        or { lat = stats.summary(finds, "lat").median, lon = stats.summary(finds, "lon").median }
    local locations = {}
    for _, p in ipairs(opensak.centers()) do locations[norm(p.name)] = p end
    home = locations[norm("★ Home")] or home

    -- The most found cache types on their own, the rest as "Other", so that the
    -- stacked chart stays readable. *main* is the set of types shown on their own,
    -- *kinds* the names in the order of the chart.
    local types = stats.group(finds, "type", { sort = "count" })
    local main, kinds = {}, {}
    for i, t in ipairs(types) do
        if i <= MAIN_TYPES then
            main[t.key] = true
            kinds[#kinds + 1] = t.key
        elseif i == MAIN_TYPES + 1 then
            kinds[#kinds + 1] = "Other"
        end
    end

    -- Compass directions, clockwise from north as the rose chart needs them.
    local DIRS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }

    -- Fields of our own, per find. They are stored in the find itself, so that the
    -- stats functions can group and sort by them like by any other field.
    local previous                           -- the last find that counts for the distance travelled
    for _, c in ipairs(finds) do
        c.year = date.period(c.found_date, "year")
        c.fmonth = c.found_date:sub(6, 7)    -- "01".."12"
        c.fday = c.found_date:sub(9, 10)     -- "01".."31"
        if c.hidden then
            c.hdyear = date.period(c.hidden, "year")
            c.hdmonth = c.hidden:sub(6, 7)
            c.hdday = c.hidden:sub(9, 10)
        end
        c.kind = main[c.type] and c.type or "Other"
        local from = locations[norm(user_text(c, HOME_FIELD))] or home
        local deg = opensak.coords.bearing(from.lat, from.lon, c.lat, c.lon)
        -- Each direction covers 45°, centred on it: the half sector (22.5°) is added
        -- before dividing, and % 8 brings 337.5° to 360° back to north.
        c.dir = DIRS[math.floor((deg + 22.5) / 45) % 8 + 1]
        c.home_km = opensak.coords.distance(from.lat, from.lon, c.lat, c.lon)
        c.band = distance_band(c.home_km)
        if c.elevation then c.elevation_band = elevation_band(c.elevation) end
        -- Age when found: from the date in PLACED_DATE_FIELD (YYYY-MM-DD), else
        -- from the hidden date. Found before it was placed: left out.
        local placed = user_text(c, PLACED_DATE_FIELD):sub(1, 10)
        if not placed:match("^%d%d%d%d%-%d%d%-%d%d$") or not date.parse(placed) then
            placed = c.hidden
        end
        local age = placed and date.diff(placed, c.found_date)
        if age and age >= 0 then
            c.age = age
            c.age_band = age_band(age)
        end
        -- Distance from the previous find; "X" in SKIP_FIELD: not counted.
        c.traveled = 0
        if not previous then
            previous = c
        elseif user_text(c, SKIP_FIELD) ~= "X" then
            -- Rounded per find, so that the yearly sums match the list of finds.
            -- A skipped find does not become *previous* either: the next distance
            -- is measured from the last find that counted.
            c.traveled = math.floor(opensak.coords.distance(previous.lat, previous.lon, c.lat, c.lon) + 0.5)
            previous = c
        end
    end
    timed("Found: fields per find")

    -- Statistics: the figures for the tiles, tables and charts of the first tab.
    local days = stats.summary(finds, "found_date")      -- count, distinct days, min, max
    -- Days from the first to the last find, both included.
    local span = date.diff(days.min, days.max) + 1
    -- Waymarks and benchmarks are not geocaches: they get a tile of their own.
    -- The type is matched by its words, in any case. Waymarks imported as another
    -- type are told by their code, which starts with "WM".
    local other_finds = 0
    for _, c in ipairs(finds) do
        local t = norm(c.type)
        if t:find("waymark", 1, true) or t:find("benchmark", 1, true) or c.code:upper():sub(1, 2) == "WM" then
            other_finds = other_finds + 1
        end
    end
    local streak = stats.streaks(finds, "found_date")
    local year_ago = date.format(os.time() - 365 * 86400, "%Y-%m-%d")
    local last_year = 0
    for _, c in ipairs(finds) do
        if c.found_date >= year_ago then last_year = last_year + 1 end
    end
    local years = stats.group(finds, "found_date", { period = "year", count_distinct = "found_date", sum = "traveled" })
    local by_type = stats.pivot(finds, "year", "kind", { cols = kinds })
    local containers = stats.group(finds, "container", { sort = "count" })
    local by_dir, directions = counts(finds, "dir"), {}
    -- All eight directions in order, also those without a find.
    for i, d in ipairs(DIRS) do directions[i] = { key = d, count = by_dir[d] or 0 } end
    local dt = dt_matrix(finds)
    -- Milestones: every 100, 500 or 1000 finds, so that the table stays short.
    local step = MILESTONE_STEP or (#finds < 1000 and 100 or #finds < 5000 and 500 or 1000)
    local milestones = stats.every(finds, step, { date = "found_date" })
    timed("Found: summary, years, types, directions, D/T, milestones")

    -- Finds per region for the maps and tables. States and counties are limited to
    -- one country each, because the same name can occur in several countries.
    local countries = stats.group(finds, "country", { sort = "count" })
    local home_country = COUNTRY or (countries[1] and countries[1].key)
    local home_states = home_country
        and stats.group(where(finds, "country", home_country), "state", { sort = "count" }) or {}
    local states = stats.group(finds, "state", { sort = "count" })
    local counties = stats.group(where(finds, "country", COUNTY_COUNTRY), "county", { sort = "count" })

    -- Regions named by *rows* ({key =, count =}), matched to the boundary data
    -- like the maps match them. *layer* is "country" or "state", *within* the
    -- country of the states. Returns "n / all", or only the number of rows if there
    -- is no boundary data; names that match none are kept in unmatched_rows.
    local unmatched_rows = {}
    local function coverage(rows, layer, within)
        local all, unmatched = opensak.geo.regions(layer, { within = within, rows = rows })
        if not all then return tostring(#rows) end      -- no boundary data
        local n = 0
        ---@diagnostic disable-next-line: undefined-field
        for _, r in ipairs(all) do if r.count then n = n + 1 end end   -- with rows, regions get a count
        local count_of = {}
        for _, r in ipairs(rows) do count_of[r.key] = r.count end
        for _, k in ipairs(unmatched or {}) do
            unmatched_rows[#unmatched_rows + 1] = { layer = layer, key = k, count = count_of[k] }
        end
        return n .. " / " .. #all
    end
    local countries_shown = coverage(countries, "country")
    local states_shown = home_country and coverage(home_states, "state", home_country) or "0"
    timed("Found: regions and coverage")

    -- Records. A record is left out if no find has the value it is about.
    local rec = new_records(finds)
    rec.positions()
    local c
    c = rec.extreme("hidden", false); if c then rec.add("Oldest cache found", c.hidden, c) end
    c = rec.extreme("hidden", true);  if c then rec.add("Newest cache found", c.hidden, c) end
    c = rec.extreme("age", true);     if c then rec.add("Oldest cache when found", c.age .. " days", c) end
    c = rec.extreme("age", false);    if c then rec.add("Youngest cache when found", c.age .. " days", c) end
    c = rec.extreme("home_km", true)
    if c then rec.add("Farthest from home", string.format("%.0f km", c.home_km), c) end
    c = rec.extreme("favorite_points", true)
    if c then rec.add("Most favourite points", c.favorite_points, c) end
    rec.busiest_day(finds, "found_date")

    -- Weekend (Saturday + Sunday) with the most finds: each find on a weekend
    -- gets the date of its Saturday as key.
    -- day_at: the time (as from os.time) of *day* ("YYYY-MM-DD") plus *offset* days.
    -- Noon avoids daylight-saving shifts; os.time accepts days outside the month.
    local function day_at(day, offset)
        local y, m, d = day:match("^(%d+)-(%d+)-(%d+)")
        return os.time{ year = y, month = m, day = d + offset, hour = 12 }
    end
    local weekend_finds = {}
    for _, x in ipairs(finds) do
        local wday = os.date("*t", day_at(x.found_date, 0)).wday   -- 1 = Sun, 7 = Sat
        if wday == 7 or wday == 1 then
            weekend_finds[#weekend_finds + 1] = {
                weekend = os.date("%Y-%m-%d", day_at(x.found_date, wday == 7 and 0 or -1)) }
        end
    end
    local best_weekend = stats.sort(stats.group(weekend_finds, "weekend"), "-count", "key")[1]
    if best_weekend then
        rec.add("Weekend with the most finds", best_weekend.count .. " on " .. best_weekend.key
            .. " – " .. os.date("%Y-%m-%d", day_at(best_weekend.key, 1)))
    end
    local best_month = stats.sort(stats.group(finds, "found_date", { period = "month" }), "-count", "key")[1]
    if best_month then
        rec.add("Calendar month with the most finds", best_month.count .. " in " .. best_month.key)
    end

    -- Adds the record *label*: the day with the most different values of *field*;
    -- ties: the earliest day. Finds without a value, or that *keep* (if given)
    -- rejects, are left out. Returns nothing.
    local function most_per_day(label, field, keep)
        -- Day → set of values; a set counts each value once.
        local sets = {}
        for _, x in ipairs(finds) do
            local val = x[field]
            if val and val ~= "" and (not keep or keep(x)) then
                sets[x.found_date] = sets[x.found_date] or {}
                sets[x.found_date][val] = true
            end
        end
        -- pairs() has no fixed order, so ties are decided by the day: the result is
        -- the same on every run.
        local best_day, best
        for day, set in pairs(sets) do
            local list = {}
            for val in pairs(set) do list[#list + 1] = val end
            if not best or #list > #best or (#list == #best and day < best_day) then
                best_day, best = day, list
            end
        end
        if not best then return end
        table.sort(best)
        rec.add(label, #best .. " on " .. best_day .. ": " .. table.concat(best, ", "))
    end
    -- Location records: finds with "X" in SKIP_FIELD are left out. Returns true if
    -- find *x* counts.
    local function not_x(x) return user_text(x, SKIP_FIELD) ~= "X" end
    most_per_day("Most cache types in a day", "type")
    most_per_day("Most countries in a day", "country", not_x)
    most_per_day("Most states in a day", "state", not_x)
    most_per_day("Most counties in a day", "county", not_x)
    timed("Found: records")

    -- The highest and the lowest finds, in one list sorted by elevation, highest
    -- first, so the lowest find comes last. Finds without an elevation are left
    -- out, and their number is shown below the chart.
    local with_elevation, extremes = {}, {}
    for _, x in ipairs(finds) do
        if x.elevation then with_elevation[#with_elevation + 1] = x end
    end
    for _, e in ipairs{ { "Highest", "-elevation" }, { "Lowest", "elevation" } } do
        local sorted = stats.sort(with_elevation, e[2], "found_date", "code")
        for i = 1, math.min(ELEVATION_FINDS, #sorted) do
            local x = sorted[i]
            extremes[#extremes + 1] = { rank = e[1] .. " " .. i, elevation = math.floor(x.elevation + 0.5),
                                        code = x.code, name = x.name, url = x.url, type = x.type,
                                        country = x.country, found_date = x.found_date }
        end
    end
    extremes = stats.sort(extremes, "-elevation", "found_date", "code")
    local no_elevation = #finds - #with_elevation

    -- The finds with the most favourite points, most first; ties: found first.
    -- Finds without favourite points are left out.
    local favourites = {}
    for _, x in ipairs(finds) do
        if (x.favorite_points or 0) > 0 then favourites[#favourites + 1] = x end
    end
    favourites = stats.sort(favourites, "-favorite_points", "found_date", "code")
    for i = #favourites, TOP_FAVOURITES + 1, -1 do favourites[i] = nil end
    local top_favourites = {}
    for i, x in ipairs(favourites) do
        top_favourites[i] = { rank = i, fp = x.favorite_points, code = x.code, name = x.name,
                              url = x.url, type = x.type, found_date = x.found_date }
    end
    timed("Found: highest and lowest finds")

    -- The tabs: lists of HTML parts in the order shown. Names that come from the
    -- data or the settings are escaped, as they could contain "<" or "&".
    local statistics = {
        timed("Found: tiles", html.tiles{
            { label = "cache finds", value = days.count - other_finds },
            { label = "other finds", value = other_finds },
            { label = "cache days", value = days.distinct },
            { label = "finds per cache day", value = string.format("%.2f", days.count / days.distinct) },
            { label = "finds per day", value = string.format("%.2f", days.count / span) },
            { label = "in the last 365 days", value = last_year },
            { label = "longest streak (days)", value = streak.longest.days },
            { label = "longest break (days)", value = streak.gap and streak.gap.days or 0 },
            { label = "D/T combinations", value = dt.filled .. " / 81" },
            { label = "countries", value = countries_shown },
            { label = "states in " .. (home_country or "?"), value = states_shown },
        }),

        "<h2>Finds per year</h2>",
        timed("Found: finds per year chart", chart.bar(by_type, { width = 900, height = 320 })),
        timed("Found: finds per year table",
            html.table(years, { columns = { { "key", "Year" }, { "count", "Finds" }, { "distinct", "Cache days" },
                                            { "sum", "Distance, km" } },
                                bars = { "count" } })),
        -- One row per find, so folded: click to open.
        "<details><summary>Distance travelled per find</summary>"
            .. timed("Found: distance travelled per find", html.table(finds, { columns = { "name", "traveled" } }))
            .. "</details>",

        "<h2>Total finds</h2>",
        timed("Found: total finds", total_chart(finds, "found_date", 900)),

        "<h2>Finds per placed month</h2>",
        timed("Found: finds per placed month", month_matrix(finds, "hdyear", "hdmonth")),

        "<h2>Finds by Placed Date</h2>",
        timed("Found: finds by placed date", month_matrix(finds, "hdday", "hdmonth", true)),

        "<h2>Finds by Found Date</h2>",
        timed("Found: finds by found date", month_matrix(finds, "fday", "fmonth", true)),

        html.columns(
            "<h2>Age of cache when found</h2>"
                .. timed("Found: age of cache when found",
                    chart.bar(count_ages("age_band"), { horizontal = true, width = 440, labels = true })),
            "<h2>Finds per weekday</h2>" .. timed("Found: finds per weekday", weekday_chart(finds, "found_date"))
        ),

        html.columns(
            "<h2>Distance from home</h2>"
                .. timed("Found: distance from home",
                    chart.bar(count_distances("band"), { horizontal = true, width = 440 })),
            "<h2>Direction from home</h2>"
                .. timed("Found: direction from home", chart.rose(directions, { width = 360 }))
        ),

        html.columns(
            "<h2>Finds per container size</h2>"
                .. timed("Found: finds per container size",
                    chart.bar(containers, { horizontal = true, width = 440, labels = true })),
            "<h2>Finds per cache type</h2>"
                .. timed("Found: finds per cache type",
                    chart.bar(types, { horizontal = true, width = 440, labels = true }))
        ),

        "<h2>Difficulty / terrain</h2>",
        timed("Found: difficulty / terrain", html.matrix(dt, { row_title = "D", col_title = "T", totals = true })),

        "<h2>Elevation</h2>",
        timed("Found: elevation chart",
            chart.bar(count_elevations("elevation_band"), { horizontal = true, width = 900, labels = true })),
        no_elevation > 0 and ("<p>" .. no_elevation .. " finds without an elevation are left out.</p>") or "",
        '<div class="elevations">' .. timed("Found: elevation table", html.table(extremes, {
            columns = { { "rank", "Find" }, { "elevation", "Elevation, m" }, { "code", "Code" }, { "name", "Name" },
                        { "type", "Type" }, { "country", "Country" }, { "found_date", "Found" } },
            link = { code = "url" },
        })) .. "</div>",

        "<h2>Records</h2>",
        timed("Found: records table", rec.html()),

        "<h2>Most favourite points</h2>",
        timed("Found: most favourite points", #top_favourites > 0 and html.table(top_favourites, {
            columns = { { "rank", "#" }, { "fp", "FP" }, { "code", "Code" }, { "name", "Name" },
                        { "type", "Type" }, { "found_date", "Found" } },
            link = { code = "url" }, bars = { "fp" },
        }) or "<p>None of your finds has favourite points.</p>"),

        "<h2>Milestones</h2>",
        timed("Found: milestones", html.table(milestones, {
            columns = { { "n", "Find" }, { "found_date", "Date" }, { "days", "Days" },
                        { "code", "Code" }, { "name", "Name" }, { "type", "Type" } },
            link = { code = "url" },
        })),
    }
    local maps = {
        "<h2>Where you found them</h2>",
        timed("Found: map of finds", chart.points(finds, { label = "name", width = 900 })),

        "<h2>Countries</h2>",
        timed("Found: countries map", chart.map(countries, { width = 900 })),
        "<h2>Finds per country</h2>",
        timed("Found: finds per country",
            html.table(countries, { columns = { { "key", "Country" }, { "count", "Finds" } }, bars = { "count" } })),

        "<h2>States in " .. html.escape(home_country or "?") .. "</h2>",
        timed("Found: states map",
            chart.map(home_states, { layer = "state", within = home_country, extent = "all", width = 900 })),
        "<h2>All states</h2>",
        timed("Found: all states",
            html.table(states, { columns = { { "key", "State" }, { "count", "Finds" } }, bars = { "count" } })),

        "<h2>Counties in " .. html.escape(COUNTY_COUNTRY) .. "</h2>",
        timed("Found: counties map",
            chart.map(counties, { layer = "county", within = COUNTY_COUNTRY, extent = "all", width = 900 })),
    }
    if #unmatched_rows > 0 then
        maps[#maps + 1] = "<h2>Names that match no region</h2>"
            .. "<p>Countries and states as written in the cache data that are not in the "
            .. "boundary data (e.g. another spelling or language); they are not counted "
            .. "in the tiles and maps.</p>"
            .. html.table(unmatched_rows, { columns = { { "layer", "Kind" }, { "key", "Name" },
                                                        { "count", "Finds" } } })
    end
    local banners = timed("Found: banners", banner_section(finds, "found_date", "found"))
    return { statistics = statistics, maps = maps, banners = { banners } },
        db_name .. " · " .. days.min .. " to " .. days.max, #finds .. " finds"
end

-- ── 3. Owned caches ──────────────────────────────────────────────────────
-- Collects your caches and the logs they received, and builds the "Owned" tabs.
-- Takes and returns the same as find_part().
local function owned_part(db_name)
    local today = os.date("%Y-%m-%d") --[[@as string]]

    -- OWNER is matched to the owner name in Lua, which compares non-ASCII
    -- names correctly (SQLite's lower() does not). Else the caches OpenSAK
    -- marks as yours from the account in Settings.
    local codes = {}
    show_progress("Owned: reading caches")
    if OWNER then
        for r in opensak.sql_each("SELECT gc_code AS code, owner_name AS owner FROM caches "
                .. "WHERE owner_name IS NOT NULL", nil, { database = PLACED_DATABASE }) do
            if norm(r.owner) == norm(OWNER) then codes[#codes + 1] = r.code end
        end
    else
        for _, r in ipairs(opensak.sql("SELECT gc_code AS code FROM caches WHERE is_owner",
                nil, { database = PLACED_DATABASE })) do
            codes[#codes + 1] = r.code
        end
    end
    if #codes == 0 then
        return nil, "No caches owned by " .. (OWNER or "you") .. " in " .. db_name .. "."
            .. (OWNER and "" or " Set your geocaching.com username in Settings, or OWNER in the macro.")
    end

    -- Whether cache type *t* is an event; the types have different names, e.g.
    -- "Cache In Trash Out Event". Returns a position (true) or nil.
    local function is_event(t)
        return t:find("Event") or t:find("Celebration") or t:find("Block Party")
    end
    -- Your caches with the values the logs are added to; by_code finds the cache
    -- of a log.
    local caches, by_code = {}, {}
    for c in opensak.caches{
        codes = codes, database = PLACED_DATABASE,
        fields = { "name", "type", "container", "difficulty", "terrain", "hidden", "available",
                   "archived", "lat", "lon", "elevation", "favorite_points", "find_count", "url",
                   "last_log_date", "county", "custom" },
    } do
        c.event = is_event(c.type) and true or false
        c.status = c.archived and "Archived" or (c.available and "Active" or "Disabled")
        c.fp = c.favorite_points or 0
        c.logged = 0                 -- find logs in the database
        caches[#caches + 1] = c
        by_code[c.code] = c
        show_rows("Owned: %d caches read", #caches)
    end
    -- Oldest first; caches without a hidden date come last.
    caches = stats.sort(caches, "hidden", "code")
    timed("Owned: " .. #caches .. " caches loaded and sorted")

    -- The logs your caches received, oldest first. One query for all caches:
    -- the codes go in as one JSON list, as SQLite limits the number of parameters.
    -- Your own logs are left out.
    local FIND_TYPES = { ["Found it"] = true, ["Attended"] = true, ["Webcam Photo Taken"] = true }
    local json = {}
    for i, code in ipairs(codes) do json[i] = '"' .. code:gsub('[\\"]', "\\%0") .. '"' end
    local finds, per_day = {}, {}          -- finds with a date; finds per cache and day
    local log_types = {}                   -- log type → number of logs
    local finders = {}                     -- who → { finder = name, count = caches found, caches = set }
    local attendees, n_attendees = {}, 0   -- who → true
    local words, longest_log = { sum = 0, n = 0 }, nil
    local logs_read = 0                    -- for the progress window
    show_progress("Owned: reading logs")
    for r in opensak.sql_each([[
        SELECT c.gc_code AS code, l.log_type AS type, date(l.log_date) AS day,
               l.finder AS finder, l.finder_id AS finder_id, l.text AS text
        FROM logs l JOIN caches c ON c.id = l.cache_id
        WHERE c.gc_code IN (SELECT value FROM json_each(:codes)) AND NOT l.logged_by_owner
        ORDER BY l.log_date, l.id]], { codes = "[" .. table.concat(json, ",") .. "]" },
        { database = PLACED_DATABASE }) do
        logs_read = logs_read + 1
        show_rows("Owned: %d logs read", logs_read)
        log_types[r.type] = (log_types[r.type] or 0) + 1
        local c = by_code[r.code]
        if c and FIND_TYPES[r.type] then
            c.logged = c.logged + 1
            -- A finder is told apart by id, as the name can change; without an id, by
            -- name.
            local who = r.finder_id and text.trim(r.finder_id) ~= "" and r.finder_id
                or r.finder and norm(r.finder)
            if who then
                local f = finders[who] or { count = 0, caches = {} }
                finders[who] = f
                f.finder = r.finder or who                -- the name of the latest log
                if not f.caches[r.code] then f.caches[r.code], f.count = true, f.count + 1 end
            end
            if who and c.event and not attendees[who] then
                attendees[who], n_attendees = true, n_attendees + 1
            end
            if r.day then
                finds[#finds + 1] = { day = r.day, year = date.period(r.day, "year"), month = r.day:sub(6, 7) }
                c.last_found = r.day                      -- logs come oldest first
                local key = r.code .. " " .. r.day
                per_day[key] = (per_day[key] or 0) + 1
            end
            -- Words of the log: runs of characters without a space.
            local n = 0
            for _ in (r.text or ""):gmatch("%S+") do n = n + 1 end
            if n > 0 then
                words.sum, words.n = words.sum + n, words.n + 1
                if not longest_log or n > longest_log.words then
                    longest_log = { words = n, cache = c }
                end
            end
        end
    end
    timed("Owned: logs read")

    -- Fields of our own, per cache, and the totals. The find count from the import
    -- is preferred, as the database may not hold all logs.
    local total_finds, fp_total, events, hard = 0, 0, 0, 0
    for _, c in ipairs(caches) do
        c.finds = c.find_count or c.logged
        total_finds = total_finds + c.finds
        fp_total = fp_total + c.fp
        if c.event then events = events + 1 end
        if (c.difficulty or 0) >= 3 or (c.terrain or 0) >= 3 then hard = hard + 1 end
        c.fp_share = c.finds > 0 and string.format("%.0f %%", 100 * c.fp / c.finds) or ""
        c.fp_ratio = c.finds > 0 and c.fp / c.finds or -1   -- for sorting; -1: no finds
        if c.hidden then
            c.year = date.period(c.hidden, "year")
            c.hmonth = c.hidden:sub(6, 7)
            c.hday = c.hidden:sub(9, 10)
            -- Lifetime: until today, or for an archived cache until its last log.
            -- An archived cache without a log gets no lifetime (stop is false), and an
            -- event neither: it takes place on one day.
            local stop = c.archived and c.last_log_date or (not c.archived and today)
            if stop and not c.event then c.lifetime = date.diff(c.hidden, stop) end
            if c.lifetime and c.finds > 0 then
                c.every = c.lifetime / c.finds
                c.days_per_find = string.format("%.1f", c.every)
            end
        end
    end
    timed("Owned: fields per cache and totals")

    -- Statistics: the figures for the tiles, tables and charts of the first tab.
    local by_status = counts(caches, "status")
    local h_index = 0                  -- h of your caches have at least h favourite points
    for i, c in ipairs(stats.sort(caches, "-fp")) do
        if c.fp >= i then h_index = i end
    end
    local first_hidden = caches[1].hidden
    local span = first_hidden and date.diff(first_hidden, today) + 1 or 0
    local dt = dt_matrix(caches)
    -- *n* as a share of *of*. Returns text, e.g. "12.5 %"; "0.0 %" if *of* is 0.
    local function pct(n, of) return string.format("%.1f %%", of > 0 and 100 * n / of or 0) end

    local years = stats.group(finds, "day", { period = "year", count_distinct = "day" })
    ---@diagnostic disable-next-line: inject-field
    for _, y in ipairs(years) do y.per_day = string.format("%.2f", y.count / y.distinct) end
    local placed = stats.pivot(caches, "year", "status", { cols = { "Active", "Disabled", "Archived" } })

    -- The geocachers who found the most of your caches.
    local top = {}
    for _, f in pairs(finders) do top[#top + 1] = { finder = f.finder, count = f.count } end
    local n_finders = #top
    top = stats.sort(top, "-count", "finder")
    -- Cut after the ranking; n_finders above still counts all of them.
    for i = #top, TOP_FINDERS + 1, -1 do top[i] = nil end
    for i, r in ipairs(top) do r.rank, r.pct = i, pct(r.count, #caches) end
    timed("Owned: status, h-index, D/T, years, placed, top finders")

    -- Caching karma: finds received per find of your own, as running totals at
    -- the end of each month, from the month of your first find (before it, there is
    -- nothing to divide by).
    -- add_months: counts *rows* per month of the date *field* and stores the
    -- numbers in by_month under the name *into* ("own" or "received").
    local by_month, karma = {}, {}
    local function add_months(rows, field, into)
        for _, g in ipairs(stats.group(rows, field, { period = "month" })) do
            by_month[g.key] = by_month[g.key] or { key = g.key, own = 0, received = 0 }
            by_month[g.key][into] = g.count
        end
    end
    -- Your own finds are in the other database, so they are read here again.
    local own_finds = {}
    for x in opensak.caches{ found = true, database = FOUND_DATABASE, fields = { "found_date" } } do
        own_finds[#own_finds + 1] = x
        show_rows("Owned: %d of your own finds read for the karma", #own_finds)
    end
    add_months(own_finds, "found_date", "own")
    add_months(finds, "day", "received")
    local months = {}
    for _, m in pairs(by_month) do months[#months + 1] = m end
    if #months > 0 then months = stats.fill(months) end       -- sorted, with the months without finds
    local own_total, received_total = 0, 0
    for _, m in ipairs(months) do
        own_total, received_total = own_total + m.own, received_total + m.received
        if own_total > 0 then
            karma[#karma + 1] = { key = m.key, karma = math.floor(100 * received_total / own_total + 0.5) / 100 }
        end
    end
    timed("Owned: caching karma")

    -- Hide dates: days as rows, months as columns.
    local calendar = stats.pivot(caches, "hday", "hmonth", { rows = DD, cols = MM })
    calendar.rows, calendar.cols = DAYS, MONTHS

    -- Logs received per type, the most frequent first.
    local received = {}
    for t, n in pairs(log_types) do received[#received + 1] = { key = t, count = n } end
    received = stats.sort(received, "-count", "key")
    timed("Owned: hide dates and log types")

    -- Tables of your caches per value of a field, with their share of all. Each
    -- returns the table as HTML; *heading* is the title of its first column.
    -- share_table: the table of *rows* ({ key =, count = }). The tables get
    -- OWNED_COLOR directly, as their colour is not taken from the stylesheet.
    local function share_table(rows, heading)
        for _, r in ipairs(rows) do r.pct = pct(r.count, #caches) end
        return html.table(rows, { columns = { { "key", heading }, { "count", "Caches" }, { "pct", "Share" } },
                                  bars = { "count" }, color = OWNED_COLOR })
    end
    -- per_value: one row per value of *field*, the most frequent first.
    local function per_value(field, heading)
        return share_table(stats.group(caches, field, { sort = "count" }), heading)
    end
    local function per_step(field, heading)            -- difficulty or terrain, 1.0 to 5.0
        local n, rows = counts(caches, field), {}
        for i, s in ipairs(STEPS) do rows[i] = { key = string.format("%.1f", s), count = n[s] or 0 } end
        return share_table(rows, heading)
    end

    -- The cache with the most favourite points per value of *field*; ties: the cache
    -- hidden first. *heading* is the title of the first column. Returns the table as
    -- HTML.
    local function most_favourited(field, heading)
        local best, rows = {}, {}
        for _, x in ipairs(caches) do
            local k = x[field] or "?"
            if not best[k] or x.fp > best[k].fp then best[k] = x end
        end
        for k, x in pairs(best) do
            rows[#rows + 1] = { key = k, code = x.code, name = x.name, url = x.url,
                                fp = x.fp, fp_share = x.fp_share }
        end
        return html.table(stats.sort(rows, "-fp", "key"), {
            columns = { { "key", heading }, { "code", "Code" }, { "name", "Name" }, { "fp", "FP" },
                        { "fp_share", "FP / finds" } },
            link = { code = "url" } })
    end

    -- Records. A record is left out if no cache has the value it is about.
    local rec = new_records(caches)
    rec.positions()
    local c
    c = rec.extreme("hidden", false); if c then rec.add("Oldest", c.hidden, c) end
    c = rec.extreme("hidden", true);  if c then rec.add("Newest", c.hidden, c) end
    c = rec.extreme("finds", true);   if c then rec.add("Most finds", c.finds, c) end
    -- Most finds of one cache on one day. The keys are "code day"; ties are decided
    -- by the key, as pairs() has no fixed order.
    local day_best
    for key, n in pairs(per_day) do
        if not day_best or n > day_best.n or (n == day_best.n and key < day_best.key) then
            day_best = { key = key, n = n }
        end
    end
    if day_best then
        local code, day = day_best.key:match("^(%S+) (.+)$")
        rec.add("Most finds on one day", day_best.n .. " on " .. day, by_code[code])
    end
    rec.busiest_day(finds, "day")
    c = rec.extreme("fp", true); if c then rec.add("Most favourite points", c.fp, c) end
    -- Compared by favourites per find, not by the number of favourites.
    c = rec.extreme("fp_ratio", true, function(x) return x.finds >= MIN_FINDS end)
    if c then rec.add("Most favourites per find (" .. MIN_FINDS .. "+ finds)", c.fp_share, c) end
    c = rec.extreme("every", false)
    if c then rec.add("Found most often", "every " .. c.days_per_find .. " days", c) end
    c = rec.extreme("last_found", false, function(x) return x.status == "Active" and not x.event end)
    if c then
        rec.add("Active cache found the longest ago", c.last_found .. " ("
            .. date.diff(c.last_found, today) .. " days)", c)
    end
    c = rec.extreme("finds", true, function(x) return x.event end)
    if c then rec.add("Event with the most attendees", c.finds, c) end
    -- Adds the record *label*: average and longest lifetime of the caches that
    -- *keep* allows (nil = all). Returns nothing.
    local function lifetime(label, keep)
        local sum, n = 0, 0
        for _, x in ipairs(caches) do
            if x.lifetime and (not keep or keep(x)) then sum, n = sum + x.lifetime, n + 1 end
        end
        local longest = rec.extreme("lifetime", true, keep)
        if longest then
            rec.add(label, string.format("%.0f days on average; longest %d days", sum / n, longest.lifetime), longest)
        end
    end
    lifetime("Lifetime")
    lifetime("Lifetime of archived caches", function(x) return x.archived end)
    if longest_log then
        rec.add("Find log length", string.format("%.0f words on average", words.sum / words.n))
        rec.add("Longest find log", longest_log.words .. " words", longest_log.cache)
    end

    -- "Finds and favourites per cache" without Lab Caches, highest FP / finds first.
    -- Caches without finds come last, because their fp_ratio is -1.
    local non_lab = {}
    for _, x in ipairs(caches) do
        if x.type ~= "Lab Cache" then non_lab[#non_lab + 1] = x end
    end
    non_lab = stats.sort(non_lab, "-fp_ratio", "code")
    timed("Owned: records")

    -- The tabs: lists of HTML parts in the order shown, as in find_part().
    local statistics = {
        timed("Owned: tiles", html.tiles{
            { label = "caches", value = #caches },
            { label = "active", value = by_status.Active or 0 },
            { label = "disabled", value = by_status.Disabled or 0 },
            { label = "archived", value = by_status.Archived or 0 },
            { label = "events hosted", value = events },
            { label = "attendees of your events", value = n_attendees },
            { label = "finds received", value = total_finds },
            { label = "finds per day", value = string.format("%.2f", span > 0 and total_finds / span or 0) },
            { label = "finds per cache", value = string.format("%.1f", total_finds / #caches) },
            { label = "different finders", value = n_finders },
            { label = "favourite points", value = fp_total },
            { label = "FP h-index", value = h_index },
            { label = "D/T combinations", value = dt.filled .. " / 81" },
            { label = "D or T 3 or more", value = hard .. " (" .. pct(hard, #caches) .. ")" },
        }),

        "<h2>Finds received per year</h2>",
        timed("Owned: finds received per year",
            html.table(years, { columns = { { "key", "Year" }, { "count", "Finds" }, { "distinct", "Cache days" },
                                            { "per_day", "Finds per cache day" } },
                                bars = { "count" }, color = OWNED_COLOR })),

        "<h2>Finds received per month</h2>",
        timed("Owned: finds received per month", month_matrix(finds, "year", "month", false, OWNED_COLOR)),

        html.columns(
            "<h2>Total finds received</h2>" .. timed("Owned: total finds received", total_chart(finds, "day", 440)),
            "<h2>Caching karma</h2>"
                .. timed("Owned: caching karma chart", chart.line(karma, { y = "karma", area = true, width = 440 }))
                .. '<p class="sub">Finds your caches received for each find of your own, in total up to each month.</p>'
        ),

        html.columns(
            "<h2>Caches placed per year</h2>"
                .. timed("Owned: caches placed per year", chart.bar(placed, { width = 440 })),
            "<h2>Finds received per weekday</h2>"
                .. timed("Owned: finds received per weekday", weekday_chart(finds, "day"))
        ),

        html.columns(
            "<h2>Caches per type</h2>" .. timed("Owned: caches per type", per_value("type", "Type")),
            "<h2>Caches per size</h2>" .. timed("Owned: caches per size", per_value("container", "Size"))
        ),
        html.columns(
            "<h2>Caches per difficulty</h2>"
                .. timed("Owned: caches per difficulty", per_step("difficulty", "Difficulty")),
            "<h2>Caches per terrain</h2>" .. timed("Owned: caches per terrain", per_step("terrain", "Terrain"))
        ),

        "<h2>Difficulty / terrain</h2>",
        timed("Owned: difficulty / terrain",
            html.matrix(dt, { row_title = "D", col_title = "T", totals = true, color = OWNED_COLOR })),

        "<h2>Hide dates</h2>",
        "<p>" .. calendar.filled .. " of 366 days of the year have a cache hidden on them.</p>",
        timed("Owned: hide dates", html.matrix(calendar, { totals = true, color = OWNED_COLOR })),

        "<h2>Logs received per type</h2>",
        timed("Owned: logs received per type",
            html.table(received, { columns = { { "key", "Log type" }, { "count", "Logs" } }, bars = { "count" }, color = OWNED_COLOR })),
        "<h2>Records</h2>",
        timed("Owned: records table", rec.html()),

        "<h2>Finds and favourites per cache</h2>",
        '<div class="per-cache">' .. timed("Owned: finds and favourites per cache", html.table(non_lab, {
            columns = { { "hidden", "Hidden" }, { "last_found", "Last found" }, { "finds", "Finds" },
                        { "days_per_find", "Days / find" }, { "fp", "FP" }, { "fp_share", "FP / finds" },
                        { "code", "Code" }, { "name", "Name" }, { "type", "Type" }, { "status", "Status" } },
            link = { code = "url" }, bars = { "finds" }, color = OWNED_COLOR,
        })) .. "</div>",

        html.columns(
            "<h2>Most favourite points per type</h2>"
                .. timed("Owned: most favourite points per type", most_favourited("type", "Type")),
            "<h2>Most favourite points per size</h2>"
                .. timed("Owned: most favourite points per size", most_favourited("container", "Size"))
        ),

        "<h2>Top finders</h2>",
        "<p>The geocachers who found the most of your " .. #caches .. " caches.</p>",
        timed("Owned: top finders",
            html.table(top, { columns = { { "rank", "#" }, { "finder", "Finder" }, { "count", "Caches" },
                                          { "pct", "Share" } },
                              bars = { "count" }, color = OWNED_COLOR })),
        n_finders > #top and ("<p>" .. (n_finders - #top) .. " more geocachers found your caches.</p>") or "",

    }
    local maps = {
        "<h2>Where your caches are</h2>",
        timed("Owned: map of caches",
            chart.points(caches, { label = "name", layer = "country", width = 900, radius = 5 })),

        "<h2>Your caches in " .. html.escape(OWNED_COUNTY) .. "</h2>",
        timed("Owned: county map",
            chart.points(where(caches, "county", OWNED_COUNTY), { label = "name", layer = "county", width = 900 })),
    }
    local banners = timed("Owned: banners", banner_section(caches, "hidden", "hidden"))
    return { statistics = statistics, maps = maps, banners = { banners } },
        (OWNER or "Your caches") .. " · " .. db_name
        .. (first_hidden and (" · hidden since " .. first_hidden) or ""),
        #caches .. " owned caches with " .. total_finds .. " finds"
end

-- ── 4. Page ──────────────────────────────────────────────────────────────
-- Builds both parts, puts their tabs together, writes the page and opens it. The
-- tabs work without JavaScript: each one is a hidden radio button, and the styles
-- show the panel of the button that is chosen.
--
-- The tabs of each group: name in the result of the build function, and title.
local TABS = { { "statistics", "Statistics" }, { "maps", "Maps" }, { "banners", "Banners" } }
local inputs, group_labels, tab_labels, panels, tab_css = {}, {}, {}, {}, {}
-- Lines for the macro log, one per part that has something to report.
local done = {}
local group_end = 0                  -- progress step at which the current part ends
for _, g in ipairs{
    { id = "found", title = "Found", build = find_part, database = FOUND_DATABASE },
    { id = "owned", title = "Owned", build = owned_part, database = PLACED_DATABASE },
} do
    local parts, subtitle, summary = g.build(g.database or opensak.database())
    -- A part with nothing to report returns early: move the bar to its end.
    group_end = group_end + GROUP_STEPS[g.id]
    progress_step = group_end
    if parts then
        done[#done + 1] = summary
    else
        print(subtitle)              -- why there is nothing to report
    end
    -- The upper label opens the first tab of its group.
    group_labels[#group_labels + 1] = string.format('<label class="group %s" for="%s-%s">%s</label>',
        g.id, g.id, TABS[1][1], g.title)
    for _, t in ipairs(TABS) do
        local id = g.id .. "-" .. t[1]
        -- The first tab of all is the one chosen when the page opens.
        inputs[#inputs + 1] = string.format('<input type="radio" name="tab" id="%s" aria-label="%s: %s"%s>',
            id, g.title, t[2], #inputs == 0 and " checked" or "")
        tab_labels[#tab_labels + 1] = string.format('<label class="%s" for="%s">%s</label>', g.id, id, t[2])
        panels[#panels + 1] = string.format('<section class="panel %s" id="panel-%s"><p class="sub">%s</p>%s</section>',
            g.id, id, html.escape(subtitle), parts and table.concat(parts[t[1]], "\n") or "")
        -- Styles: the panel of the chosen tab, its label and that of its group. The
        -- outer brackets drop the second result of gsub (the number of changes).
        tab_css[#tab_css + 1] = (([[
#ID:checked ~ #panel-ID { display: block; }
#ID:checked ~ .tabbar label.group.GROUP { color: var(--accent); box-shadow: inset 0 3px var(--accent); }
#ID:checked ~ .tabbar label[for="ID"]:not(.group) { background: var(--accent); color: var(--bg); font-weight: 600; }
#ID:focus-visible ~ .tabbar label[for="ID"]:not(.group) { outline: 2px solid var(--fg); outline-offset: -4px; }
]]):gsub("ID", id):gsub("GROUP", g.id))
    end
end
-- Nothing to report in either database: no page. The reasons are in the log.
if #done == 0 then
    progress:close()
    return
end

-- Write the page, name the file in the macro log and show it. This is the last
-- moment to cancel.
show_progress("Writing the page")
local path = opensak.write_text(FILE, html.page{
    title = "Geocaching statistics",
    footer = "Written by OpenSAK " .. opensak.version() .. " on " .. os.date("%Y-%m-%d %H:%M"),
    css = CSS .. table.concat(tab_css),
    body = {
        '<div class="tabs">', table.concat(inputs),
        '<div class="tabbar">' .. table.concat(group_labels) .. table.concat(tab_labels) .. "</div>",
        table.concat(panels, "\n"), "</div>",
    },
})
progress:close()
log_time("Page written")
print(table.concat(done, ", ") .. " → " .. path)
if OPEN then opensak.open(path) end
