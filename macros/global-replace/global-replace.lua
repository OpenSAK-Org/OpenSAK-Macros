-- OpenSAK Macro
-- Name: Global Replace
-- Author: FriedrGo
-- Version: 0.1
-- Requires-API: 4
-- Description: Replaces, adds or clears the value of one field of many caches at once
-- Permissions: write
-- Headless: no
--
-- How it works
--   1. Asks in one form which caches to change (active filter, selected
--      caches or the whole database), which field (a built-in field or a
--      custom field, of type text, number, date or yes/no) and what to do
--      with it: replace the whole value, replace a piece of text (plain or
--      regular expression), add text at the start or end, or clear the
--      field.
--   2. Collects those caches and works out the new value of each one,
--      before anything is written. Every action works on the value as text;
--      the result is converted back to the field's type, and a result that
--      does not convert is left out.
--   3. Shows how many caches would change, with a few examples, and asks
--      for a Yes/No confirmation.
--   4. Writes only the caches whose value actually changes, in one
--      transaction, and reports how many were changed.

---------------------------------------------------------------------
-- Settings you can change
---------------------------------------------------------------------

-- Title of the form and of every message box.
local TITLE = "Global Replace"

-- How many example changes ("old" → "new") the confirmation shows.
local EXAMPLES = 3

-- The built-in fields the user can choose, in form order.
--   label: shown in the form's Field list
--   key:   the cache field read and written with opensak.update
--   index: only for user data: which of the four user data fields
--   type:  "text" (when left out), "integer", "real", "date" or "boolean";
--          decides how the value is shown as text and converted back
--   min, max, step: only for "real": the allowed values, e.g. 1 to 5 in
--          steps of 0.5 for Difficulty and Terrain
--   required: true for a field that must never be emptied. Name is one: a
--             cache must always have a name, and opensak.update cannot
--             clear `name` with false.
-- Adding or removing an entry here is all it takes to offer another
-- built-in field. Fields every import refreshes (Available, Archived,
-- Premium, Favourite points, Find count) are left out on purpose: a change
-- would not last. Custom fields are not listed here: they differ per
-- database, so they are read when the macro runs (step 1).
local FIELDS = {
  { label = "User data 1", key = "user_data", index = 1 },
  { label = "User data 2", key = "user_data", index = 2 },
  { label = "User data 3", key = "user_data", index = 3 },
  { label = "User data 4", key = "user_data", index = 4 },
  { label = "User note",   key = "note" },
  { label = "Macro sort",  key = "macro_sort" },
  { label = "Name",        key = "name", required = true },
  { label = "Country",     key = "country" },
  { label = "State",       key = "state" },
  { label = "County",      key = "county" },
  { label = "User sort",   key = "user_sort",  type = "integer" },
  { label = "Difficulty",  key = "difficulty", type = "real", min = 1, max = 5, step = 0.5 },
  { label = "Terrain",     key = "terrain",    type = "real", min = 1, max = 5, step = 0.5 },
  { label = "Elevation",   key = "elevation",  type = "real" },
  { label = "Hidden date", key = "hidden",     type = "date" },
  { label = "Found date",  key = "found_date", type = "date" },
  { label = "DNF date",    key = "dnf_date",   type = "date" },
  { label = "User flag",   key = "user_flag",  type = "boolean" },
  { label = "Macro flag",  key = "macro_flag", type = "boolean" },
  { label = "Locked",      key = "locked",     type = "boolean" },
  { label = "Found",       key = "found",      type = "boolean" },
  { label = "DNF",         key = "dnf",        type = "boolean" },
  { label = "FTF",         key = "ftf",        type = "boolean" },
  { label = "Watch",       key = "watch",      type = "boolean" },
}

-- The options of "Which caches". The radio field returns the chosen text,
-- so the code compares against these same constants.
local SCOPE_FILTER   = "Caches of the active filter"
local SCOPE_SELECTED = "Selected caches"
local SCOPE_ALL      = "All caches of the database"

-- The options of "Action", used the same way as the scope options above.
local MODE_WHOLE = "Replace the whole value"
local MODE_TEXT  = "Replace text"
local MODE_REGEX = "Replace text (regular expression)"
local MODE_START = "Add at the start"
local MODE_END   = "Add at the end"
local MODE_CLEAR = "Clear the field"

-- Which of the fields find, replace and case each action uses. The form
-- greys out the others, so it only asks for what the action needs.
local USES = {
  [MODE_WHOLE] = { find = false, replace = true,  case = false },
  [MODE_TEXT]  = { find = true,  replace = true,  case = true  },
  [MODE_REGEX] = { find = true,  replace = true,  case = true  },
  [MODE_START] = { find = false, replace = true,  case = false },
  [MODE_END]   = { find = false, replace = true,  case = false },
  [MODE_CLEAR] = { find = false, replace = false, case = false },
}

---------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------

-- A number as short text: whole values without decimals, others with at
-- most 10 significant digits.
--   n: the number
--   returns: e.g. "3", "3.5"
local function fmt_number(n)
  local i = math.tointeger(n)
  if i then return tostring(i) end
  return string.format("%.10g", n)
end

-- Whether field *f* is a real with allowed values from min to max in steps.
--   f: an entry of the field list
--   returns: true or false
local function has_limits(f)
  return f.min ~= nil and f.max ~= nil and f.step ~= nil
end

-- The text form of a value, which every action works on.
--   v: the value as the cache holds it (may be nil)
--   f: an entry of the field list (built-in or custom)
--   returns: the text; "" for an empty field, "yes"/"no" for a boolean
-- An empty field may come back as nil (or, for user data, as ""). Treating
-- nil as "" (or "no" for a boolean) lets every action work on a string and
-- makes an empty field compare equal to an empty result.
local function to_text(v, f)
  local t = f.type or "text"
  if t == "boolean" then
    if v then return "yes" end
    return "no"
  end
  if v == nil or v == false then return "" end
  if (t == "integer" or t == "real") and type(v) == "number" then
    return fmt_number(v)
  end
  return tostring(v)
end

-- Converts a result text back to field *f*'s type.
--   text: the new value as text
--   f: an entry of the field list (built-in or custom)
--   returns: the value to write (false clears a non-boolean field and means
--            "no" for a boolean), or nil if the text does not convert
local function convert(text, f)
  local t = f.type or "text"
  if t == "text" then
    if text == "" then return false end
    return text
  end
  local s = text:match("^%s*(.-)%s*$")   -- spaces around do not matter
  if t == "boolean" then
    s = s:lower()
    if s == "yes" or s == "true" or s == "1" then return true end
    if s == "no" or s == "false" or s == "0" or s == "" then return false end
    return nil
  end
  if s == "" then return false end
  if t == "date" then
    -- opensak.date.parse understands e.g. 2026-10-06 and 06.10.2026; the
    -- field always gets the standard form YYYY-MM-DD.
    local secs = opensak.date.parse(s)
    if not secs then return nil end
    return opensak.date.format(secs, "%Y-%m-%d")
  end
  local n = tonumber(s)
  -- n ~= n catches NaN; infinity is no sensible field value either.
  if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
  if t == "integer" then
    return math.tointeger(n)   -- nil for a number with a fractional part
  end
  if has_limits(f) then
    if n < f.min or n > f.max or ((n - f.min) / f.step) % 1 ~= 0 then return nil end
  end
  return n
end

-- What a valid value of field *f* is, for the form's error text.
--   f: an entry of the field list
--   returns: e.g. "a date like 2026-10-06"
local function hint(f)
  local t = f.type or "text"
  if t == "integer" then return "a whole number like 12" end
  if t == "real" then
    if has_limits(f) then
      return string.format("a number from %s to %s in steps of %s",
        fmt_number(f.min), fmt_number(f.max), fmt_number(f.step))
    end
    return "a number like 3.5"
  end
  if t == "date" then return "a date like 2026-10-06" end
  return "yes or no"
end

-- What kind of value field *f* holds, for the "left out" sentences.
--   f: an entry of the field list
--   returns: e.g. "whole number", "date"
local function kind(f)
  local t = f.type or "text"
  if t == "integer" then return "whole number" end
  if t == "real" then
    if has_limits(f) then
      return string.format("number from %s to %s in steps of %s",
        fmt_number(f.min), fmt_number(f.max), fmt_number(f.step))
    end
    return "number"
  end
  if t == "date" then return "date" end
  return "yes/no value"
end

-- The current value of field *f* of cache *c*, as text.
--   c: a cache from opensak.caches
--   f: an entry of the field list (built-in or custom)
--   returns: the text form (see to_text)
local function get_value(c, f)
  local v
  if f.custom then
    v = c.custom and c.custom[f.custom]
  elseif f.index then
    v = c.user_data and c.user_data[f.index]
  else
    v = c[f.key]
  end
  return to_text(v, f)
end

-- The table for opensak.update that sets field *f* to *value*.
--   f: an entry of the field list (built-in or custom)
--   value: the converted value (see convert); false clears a non-boolean
--          field, which leaves it really empty instead of holding "". A
--          required field never gets false: the form and step 4 rule that
--          out.
--   returns: the fields table for opensak.update
local function update_for(f, value)
  if f.custom then
    -- Only this one custom field changes; the others keep their values.
    return { custom = { [f.custom] = value } }
  elseif f.index then
    -- { [n] = value } changes only user data field n, not all four.
    return { user_data = { [f.index] = value } }
  end
  return { [f.key] = value }
end

-- The regular expression a replace action searches for.
--   mode: MODE_TEXT or MODE_REGEX
--   find: the text the user entered in Find
--   case: true if "Match case" is checked
--   returns: the pattern for opensak.re
local function build_pattern(mode, find, case)
  -- Plain text is escaped, so characters like . ( or * match literally.
  local pattern = find
  if mode == MODE_TEXT then pattern = opensak.re.escape(find) end
  -- (?i) at the start makes the whole pattern ignore case.
  if not case then pattern = "(?i)" .. pattern end
  return pattern
end

-- A value as the confirmation shows it.
--   v: the text
--   returns: the text in quotes, or (empty)
local function show(v)
  if v == "" then return "(empty)" end
  return '"' .. v .. '"'
end

---------------------------------------------------------------------
-- 1. Check the API
---------------------------------------------------------------------
-- opensak.update, opensak.form, opensak.re.escape and
-- opensak.custom_fields all exist from OpenSAK 1.22.0 on. Stop with a
-- clear message on older builds instead of failing halfway.

if not opensak.update or not opensak.form or not opensak.re.escape
    or not opensak.custom_fields then
  opensak.message("This macro needs a build of OpenSAK 1.22.0 or newer.", TITLE)
  return
end

-- The field types of custom fields, by their `type`. A custom field of any
-- other type is not offered, because the macro would not know how to
-- convert it.
local CUSTOM_TYPES = {
  string = "text", integer = "integer", real = "real", date = "date", boolean = "boolean",
}

-- The full field list: FIELDS, then every custom field of the active
-- database. The "Custom: " prefix keeps their labels apart from the
-- built-in ones, even if a custom field has the same name as one.
local all_fields = {}
for _, f in ipairs(FIELDS) do all_fields[#all_fields + 1] = f end
for _, cf in ipairs(opensak.custom_fields()) do
  local t = CUSTOM_TYPES[cf.type]
  if t then
    all_fields[#all_fields + 1] = { label = "Custom: " .. cf.name, custom = cf.name, type = t }
  end
end

-- The labels for the form, and a lookup from label back to field entry.
local labels, by_label = {}, {}
for _, f in ipairs(all_fields) do
  labels[#labels + 1] = f.label
  by_label[f.label] = f
end

---------------------------------------------------------------------
-- 2. Ask
---------------------------------------------------------------------
-- One form for all choices. remember = true makes OpenSAK store the
-- entered values per macro file and offer them as defaults on the next
-- run, so they are not saved a second time with opensak.settings.

local values = opensak.form{
  title = TITLE,
  remember = true,
  fields = {
    { type = "radio", id = "scope", label = "Which caches",
      options = { SCOPE_FILTER, SCOPE_SELECTED, SCOPE_ALL }, default = SCOPE_FILTER },
    { type = "choice", id = "field", label = "Field",
      options = labels, default = FIELDS[1].label },
    { type = "radio", id = "mode", label = "Action",
      options = { MODE_WHOLE, MODE_TEXT, MODE_REGEX, MODE_START, MODE_END, MODE_CLEAR },
      default = MODE_TEXT,
      -- Enables only the fields the chosen action uses.
      --   f: the open form; value: the chosen action
      -- With remember = true OpenSAK also calls this when the form opens
      -- with a remembered action, so the right fields are enabled from the
      -- start. On a first run the default action uses all three fields,
      -- which is how the form starts anyway.
      on_change = function(f, value)
        local use = USES[value] or USES[MODE_TEXT]
        f:set_enabled("find", use.find)
        f:set_enabled("replace", use.replace)
        f:set_enabled("case", use.case)
      end },
    { type = "text", id = "find", label = "Find" },
    { type = "text", id = "replace", label = "Replace with / Text" },
    { type = "checkbox", id = "case", label = "Match case", default = false },
  },
  -- Called before the form closes with OK. Returns an error text, which
  -- keeps the form open, or nil to accept the values.
  --   f: the open form; button: the button pressed (not needed here)
  validate = function(f, button)
    local mode = f:get("mode")
    local find = f:get("find") or ""
    local replace = f:get("replace") or ""
    local chosen = by_label[f:get("field")]
    if f:get("scope") == SCOPE_SELECTED and #opensak.selected() == 0 then
      return "No caches are selected in the list."
    end
    if (mode == MODE_TEXT or mode == MODE_REGEX) and find == "" then
      return "Enter the text to find."
    end
    -- Checking the pattern here lets the user fix it without losing the
    -- other inputs; a bad pattern would otherwise only fail in step 4.
    if mode == MODE_REGEX then
      local ok, err = pcall(opensak.re.match, "", build_pattern(mode, find, f:get("case")))
      if not ok then
        return "The regular expression is not valid: " .. tostring(err)
      end
    end
    -- To empty a field the user picks "Clear the field", which makes the
    -- intent explicit instead of an accidentally empty input.
    if (mode == MODE_WHOLE or mode == MODE_START or mode == MODE_END) and replace == "" then
      return "Enter the text to write."
    end
    -- "Replace the whole value" writes the same value into every cache, so
    -- whether it fits the field's type can be checked right here.
    if mode == MODE_WHOLE and chosen and convert(replace, chosen) == nil then
      return chosen.label .. " needs " .. hint(chosen) .. "."
    end
    if mode == MODE_CLEAR and chosen and chosen.required then
      return chosen.label .. " cannot be emptied."
    end
  end,
}
if not values then return end  -- cancelled: nothing is changed

local scope   = values.scope
local mode    = values.mode
local find    = values.find or ""
local replace = values.replace or ""
local case    = values.case
-- A remembered field that no longer exists falls back to the first option
-- in the form, so the label is always one of ours.
local field   = by_label[values.field] or all_fields[1]

---------------------------------------------------------------------
-- 3. Collect
---------------------------------------------------------------------
-- Read the chosen caches into a list, loading only the one field needed:
-- user data and custom fields come as a table holding all of them.

local load = field.key
if field.custom then load = "custom" end

local spec = { fields = { load } }         -- active filter
if scope == SCOPE_SELECTED then
  spec.codes = opensak.selected()          -- exactly the selected rows
elseif scope == SCOPE_ALL then
  spec.all = true                          -- every cache of the database
end

local list = {}
for c in opensak.caches(spec) do
  list[#list + 1] = c
end

if #list == 0 then
  opensak.message("There are no caches to change.", TITLE)
  return
end

---------------------------------------------------------------------
-- 4. Compute
---------------------------------------------------------------------
-- Work out the new value of every cache and keep only real changes.
-- Everything is computed before the first write, so a failing regular
-- expression or a No in step 5 leaves the database untouched.

-- The caches whose value changes, each as
-- { code = ..., old = old text, new = new text, value = value to write }.
-- Writing only real changes is faster, and caches that already have the
-- right value keep their "last changed" date.
local todo = {}

-- Caches left out instead of stopping the whole run: one odd value should
-- not keep all the other caches from being changed, and the user is told
-- how many were left out.
local invalid = 0   -- the result does not convert to the field's type
local emptied = 0   -- the result would empty a required field

-- Fills `todo` and counts `invalid` and `emptied`. No parameters and no
-- return value; runs inside pcall, because a regular expression may still
-- fail at run time (e.g. its 2 s limit per call).
local function compute()
  local pattern
  if mode == MODE_TEXT or mode == MODE_REGEX then
    pattern = build_pattern(mode, find, case)
  end
  for _, c in ipairs(list) do
    local old = get_value(c, field)
    local new
    if mode == MODE_WHOLE then
      new = replace
    elseif mode == MODE_TEXT then
      -- A function as replacement returns the text as it is, so a backslash
      -- in it is not read as a capture reference like \1.
      new = opensak.re.replace(old, pattern, function() return replace end)
    elseif mode == MODE_REGEX then
      -- Here \1 or \g<name> in the replacement insert captures on purpose.
      new = opensak.re.replace(old, pattern, replace)
    elseif mode == MODE_START then
      new = replace .. old
    elseif mode == MODE_END then
      new = old .. replace
    else  -- MODE_CLEAR
      new = ""
    end
    if new ~= old then
      local value = convert(new, field)
      if value == nil then
        invalid = invalid + 1
      elseif value == false and field.required then
        -- Only the two replace actions can empty a value here; such a cache
        -- keeps its value and is reported as left out.
        emptied = emptied + 1
      else
        -- The change is decided on the text form of the converted value, so
        -- e.g. "3.50" for a field holding 3.5 is no change.
        local new_text = to_text(value, field)
        if new_text ~= old then
          todo[#todo + 1] = { code = c.code, old = old, new = new_text, value = value }
        end
      end
    end
  end
end

local ok, err = pcall(compute)
if not ok then
  opensak.message("The replacement failed: " .. tostring(err), TITLE)
  return
end

-- The sentences about left-out caches, one per reason with a count above 0.
local left_out = {}
if invalid > 0 then
  left_out[#left_out + 1] = string.format(
    "%d caches are left out because the result is not a valid %s.", invalid, kind(field))
end
if emptied > 0 then
  left_out[#left_out + 1] = string.format(
    "%d caches are left out because %s cannot be emptied.", emptied, field.label)
end

-- Nothing to write, so there is nothing to confirm either.
if #todo == 0 then
  local text = string.format("None of the %d caches would change.", #list)
  if #left_out > 0 then text = text .. " " .. table.concat(left_out, " ") end
  opensak.message(text, TITLE)
  return
end

---------------------------------------------------------------------
-- 5. Confirm
---------------------------------------------------------------------
-- Last chance to stop: there is no undo once the values are written. A few
-- examples show the user what the action really does.

local lines = { string.format("Change %s of %d of %d caches?", field.label, #todo, #list), "" }
for i = 1, math.min(EXAMPLES, #todo) do
  local t = todo[i]
  lines[#lines + 1] = string.format("%s: %s → %s", t.code, show(t.old), show(t.new))
end
for _, sentence in ipairs(left_out) do lines[#lines + 1] = sentence end

if not opensak.confirm(table.concat(lines, "\n")) then
  return
end

---------------------------------------------------------------------
-- 6. Write
---------------------------------------------------------------------
-- Write only the caches from step 4. One transaction is much faster for
-- many caches, and it is undone completely if an error occurs.

opensak.transaction(function()
  for _, t in ipairs(todo) do
    opensak.update(t.code, update_for(field, t.value))
  end
end)

---------------------------------------------------------------------
-- 7. Report
---------------------------------------------------------------------
-- Tell the user what happened. (The "nothing changes" case was reported
-- in step 4.)

local report = string.format("%s changed in %d of %d caches.", field.label, #todo, #list)
if #left_out > 0 then report = report .. " " .. table.concat(left_out, " ") end
opensak.message(report, TITLE)
