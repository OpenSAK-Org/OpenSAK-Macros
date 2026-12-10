-- OpenSAK Macro
-- Name: Renumber User_sort
-- Author: FriedrGo
-- Version: 0.1
-- Requires-API: 3
-- Description: Renumbers the user_sort field of the chosen caches in the chosen order
-- Permissions: write
-- Headless: no
--
-- How it works
--   1. Asks which caches to renumber (active filter, whole database, or only
--      caches that already have a user_sort), in which order (current
--      user_sort, list order, or find date), the start number and the step.
--   2. Collects those caches and sorts them in the chosen order.
--   3. Gives them start, start + step, start + 2*step, ... and, after a
--      Yes/No confirmation, writes only the caches whose user_sort actually
--      changes.
--   4. Reports how many caches were changed.

---------------------------------------------------------------------
-- Settings you can change
---------------------------------------------------------------------

-- Title of the form and of every message box.
local TITLE = "Renumber User_sort"

-- The options of "Which caches". The radio field returns the chosen text,
-- so the code compares against these same constants.
local SCOPE_FILTER   = "Caches of the active filter"
local SCOPE_ALL      = "All caches of the database"
local SCOPE_NUMBERED = "Only caches that already have a user_sort"

-- The options of "Order", used the same way as the scope options above.
local ORDER_USERSORT = "Current user_sort"
local ORDER_GRID     = "Order of the list (grid)"
local ORDER_FOUND    = "Find date, oldest first"

-- Allowed ranges of "Start at" and "Step". The upper limits keep the
-- numbers in a sensible range for a sort field.
local START_MIN, START_MAX = 1, 100000
local STEP_MIN, STEP_MAX   = 1, 100

---------------------------------------------------------------------
-- 1. Check the API
---------------------------------------------------------------------
-- opensak.update and opensak.form came with OpenSAK 1.22.0. Stop with a
-- clear message on older builds instead of failing halfway.

if not opensak.update or not opensak.form then
  opensak.message("This macro needs a build of OpenSAK 1.22.0 or newer.", TITLE)
  return
end

---------------------------------------------------------------------
-- 2. Ask
---------------------------------------------------------------------
-- One form for all choices. remember = true makes OpenSAK store the
-- entered values per macro file and offer them as defaults on the next
-- run, so they are not saved a second time with opensak.settings.

-- Whether *value* is a whole number from *lo* to *hi*.
--   value: what the form field holds (a number, a string or nil)
--   lo, hi: the allowed range, both inclusive
--   returns: true or false
-- The number fields have min and max, but an empty field or a typed
-- decimal can still get through, so validate checks again.
local function whole_in_range(value, lo, hi)
  local n = tonumber(value)
  return n ~= nil and n % 1 == 0 and n >= lo and n <= hi
end

local values = opensak.form{
  title = TITLE,
  remember = true,
  fields = {
    { type = "radio", id = "scope", label = "Which caches",
      options = { SCOPE_FILTER, SCOPE_ALL, SCOPE_NUMBERED }, default = SCOPE_FILTER },
    { type = "radio", id = "order", label = "Order",
      options = { ORDER_USERSORT, ORDER_GRID, ORDER_FOUND }, default = ORDER_USERSORT },
    { type = "number", id = "start", label = "Start at",
      min = START_MIN, max = START_MAX, default = 1 },
    { type = "number", id = "step", label = "Step",
      min = STEP_MIN, max = STEP_MAX, default = 1 },
  },
  -- Called before the form closes with OK. Returns an error text, which
  -- keeps the form open, or nil to accept the values.
  --   f: the open form; button: the button pressed (not needed here)
  validate = function(f, button)
    -- The grid order is only known for the caches the active filter shows.
    if f:get("order") == ORDER_GRID and f:get("scope") ~= SCOPE_FILTER then
      return "The list order is only known for the caches of the active filter."
    end
    if not whole_in_range(f:get("start"), START_MIN, START_MAX) then
      return "Start at must be a whole number from 1 to 100000."
    end
    if not whole_in_range(f:get("step"), STEP_MIN, STEP_MAX) then
      return "Step must be a whole number from 1 to 100."
    end
  end,
}
if not values then return end  -- cancelled: nothing is changed

local scope = values.scope
local order = values.order
-- validate has made sure both are whole numbers in range; tointeger turns
-- e.g. 5.0 into 5, so the numbers written are integers.
local start = math.tointeger(tonumber(values.start))
local step  = math.tointeger(tonumber(values.step))

---------------------------------------------------------------------
-- 3. Collect
---------------------------------------------------------------------
-- Read the chosen caches into a list, loading only the fields needed:
-- user_sort always, found_date only for the find-date order.

local fields = { "user_sort" }
if order == ORDER_FOUND then fields[#fields + 1] = "found_date" end

-- Without filter keys or `all`, opensak.caches iterates the active filter
-- in grid order, which the "Order of the list" option relies on.
local spec = { fields = fields }      -- active filter, in grid order
if scope ~= SCOPE_FILTER then
  spec.all = true                     -- every cache of the database
end

local list = {}
for c in opensak.caches(spec) do
  -- SCOPE_NUMBERED reads all caches, then keeps those with a number.
  if scope ~= SCOPE_NUMBERED or type(c.user_sort) == "number" then
    list[#list + 1] = c
  end
end

if #list == 0 then
  opensak.message("There are no caches to renumber.", TITLE)
  return
end

---------------------------------------------------------------------
-- 4. Sort
---------------------------------------------------------------------
-- Put the list in the chosen order. Ties are broken by cache code, so two
-- runs with the same choices always give the same numbers.

-- A compare function for table.sort: ascending by *key*; caches without a
-- value come last; ties by cache code.
--   key: the field to sort by, e.g. "user_sort" or "found_date"
--   returns: function(a, b) that is true when cache a comes before cache b
local function by(key)
  return function(a, b)
    local ka, kb = a[key], b[key]
    if ka ~= nil and kb ~= nil and ka ~= kb then return ka < kb end
    if (ka == nil) ~= (kb == nil) then return ka ~= nil end
    return a.code < b.code
  end
end

if order == ORDER_USERSORT then
  table.sort(list, by("user_sort"))
elseif order == ORDER_FOUND then
  table.sort(list, by("found_date"))    -- "YYYY-MM-DD" sorts as text
end   -- ORDER_GRID: not sorted, the list already has the grid order

---------------------------------------------------------------------
-- 5. Number and write
---------------------------------------------------------------------
-- The first cache gets start, each next one the previous number plus step.
-- The new numbers are worked out first, so the user can be asked before
-- anything is written.

local last = start + (#list - 1) * step   -- number of the last cache

-- The caches whose number changes, each as { code = ..., n = new number }.
-- Write only real changes: it is faster, and caches that already have the
-- right number keep their "last changed" date.
local todo = {}
for i, c in ipairs(list) do
  local n = start + (i - 1) * step
  if c.user_sort ~= n then
    todo[#todo + 1] = { code = c.code, n = n }
  end
end

-- Nothing to write, so there is nothing to confirm either.
if #todo == 0 then
  opensak.message(string.format("All %d caches already had these numbers.", #list), TITLE)
  return
end

-- Last chance to stop: there is no undo once the numbers are written.
if not opensak.confirm(string.format("Renumber %d of %d caches (%d–%d)?",
    #todo, #list, start, last)) then
  return
end

-- Writes the new number of every cache in `todo`.
-- No parameters and no return value.
local function write_all()
  for _, t in ipairs(todo) do
    opensak.update(t.code, { user_sort = t.n })
  end
end

-- One transaction: much faster, and undone completely on an error
if opensak.transaction then
  opensak.transaction(write_all)
else
  write_all()
end

---------------------------------------------------------------------
-- 6. Report
---------------------------------------------------------------------
-- Tell the user what happened: how many caches changed and which range of
-- numbers the chosen caches have now. (The "nothing changed" case was
-- reported in step 5.)

opensak.message(string.format("%d of %d caches renumbered (%d–%d).",
  #todo, #list, start, last), TITLE)