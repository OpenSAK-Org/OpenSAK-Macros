# Spec: OpenSAK macro "Increment User_sort (current cache)"

Write an OpenSAK Lua macro that follows this spec exactly. The output is two
files: `increment-usersort-current.lua`, valid Lua 5.4, and
`README-increment-usersort-current.md`, which describes the macro for its users (see
"README").

If one of these files already exists, change it as little as possible: make
only the changes this spec requires and keep everything else as it is
(wording, order, formatting, comments). Do not rewrite or reformat parts that
already meet the spec.

## Goal

Give the cache selected in OpenSAK's grid the next free number in its
`user_sort` field: the highest `user_sort` in the whole active database plus
`INCREMENT` (default 1). This lets a user number caches one at a time, e.g. in
the order they plan to visit them.

## Header

The file starts with exactly these comment lines (the OpenSAK macro header):

```lua
-- OpenSAK Macro
-- Name: Increment User_sort (current cache)
-- Author: FriedrGo
-- Version: 0.1
-- Requires-API: 3
-- Description: Gives the selected cache the next free user_sort number (highest in the database + increment -default 1-).
-- Permissions: write
-- Headless: no 
```

Then an empty comment line (`--`) and a short "How it works" comment
describing the three steps below.

- `Requires-API: 3`: every function used exists in API 3
  (`opensak.update` since 3, the `all` option of `opensak.caches` since 3).
- `Permissions: write`: the macro changes cache data with `opensak.update`.
- No `Network` line: the macro does not contact any web site.

## Settings

At the top, in a "Settings you can change" section:

- `local INCREMENT = 1`: the step added to the highest number.
- `local TITLE = "Increment User_sort"`: used as the title of every message box.

## Behaviour

1. **Check the API.** If `opensak.update` does not exist, show
   `"This macro needs a build of OpenSAK 1.22.0 or newer."` with
   `opensak.message(text, TITLE)` and stop (`return`).
2. **Get the selected cache** with `opensak.current()`. If it returns `nil`,
   show `"Select a cache in the list first."` and stop.
3. **Find the highest `user_sort` in the whole database**, by SQL:
   - `opensak.sql("SELECT MAX(user_sort) AS m FROM caches WHERE parent_gc_code IS NULL")`
   - Do not change the user's filter or sort order.
4. **Compute** `new_user_sort = max_user_sort + INCREMENT`. If no cache has a
   number yet, the result is `INCREMENT` (i.e. `1`).
5. **Write** it with `opensak.update(c.code, { user_sort = new_user_sort })`.
6. **Confirm** with `opensak.message(c.code .. ": user_sort set to " ..
   new_user_sort .. ".", TITLE)`.

## Style

- Section separators made of dashed comment lines, one section per step:
  "Settings you can change", "1. The selected cache",
  "2. Look up highest number in field user_sort and increment it",
  "3. Write".
- Two-space indentation, `local` for every variable, no globals other than
  `opensak`.
- No unused helpers or variables.

## Out of scope

- Other databases than the active one.
- Changing more than the one selected cache.
- Checking whether the selected cache already has the highest number: it
  always gets a new, higher number.
