# Spec: OpenSAK macro "Renumber User_sort"

Write an OpenSAK Lua macro that follows this spec exactly. The output is two
files: `renumber-usersort.lua`, valid Lua 5.4, and
`README-renumber-usersort.md`, which describes the macro for its users (see
"README").

If one of these files already exists, change it as little as possible: make
only the changes this spec requires and keep everything else as it is
(wording, order, formatting, comments). Do not rewrite or reformat parts that
already meet the spec.

## Goal

Give a set of caches new, gap-free `user_sort` numbers (e.g. 1, 2, 3, …)
in a chosen order. Which caches, which order, the start number and the step
are asked in a form every time the macro runs. Typical use: repair a "find
number" sequence that has gaps or duplicates, or number a set of caches in
the order they are shown.

## Header

The file starts with exactly these comment lines (the OpenSAK macro header):

```lua
-- OpenSAK Macro
-- Name: Renumber User_sort
-- Author: FriedrGo
-- Version: 0.1
-- Requires-API: 3
-- Description: Renumbers the user_sort field of the chosen caches in the chosen order
-- Permissions: write
-- Headless: no
```

Then an empty comment line (`--`) and a short "How it works" comment
describing the steps below.

- `Requires-API: 3`: every function used exists in API 3
  (`opensak.form`, `opensak.update` and the `all` option of `opensak.caches`).
- `Permissions: write`: the macro changes cache data with `opensak.update`.
- No `Network` line: the macro does not contact any web site.

## Settings

At the top, in a "Settings you can change" section:

- `local TITLE = "Renumber User_sort"`: the title of the form and of every
  message box.

## The form

Show one `opensak.form{ title = TITLE, remember = true, fields = { … } }`.
With `remember = true` the form starts with the user's choices from the last
run. The values the user entered are stored per macro file and are the
defaults of the next run; that is what `remember = true` does. Do not store
them a second time with `opensak.settings`. If the user cancels (the form returns `nil`), stop without changing
anything.

| id | type | Label | Options / limits | Default |
|---|---|---|---|---|
| `scope` | `radio` | Which caches | `Caches of the active filter`, `All caches of the database`, `Only caches that already have a user_sort` | `Caches of the active filter` |
| `order` | `radio` | Order | `Current user_sort`, `Order of the list (grid)`, `Find date, oldest first` | `Current user_sort` |
| `start` | `number` | Start at | `min = 1`, `max = 100000` | `1` |
| `step` | `number` | Step | `min = 1`, `max = 100` | `1` |

The form needs a `validate = function(f, button) … end` that returns an
error text (keeping the form open) when:

- `order` is "Order of the list (grid)" but `scope` is not "Caches of the
  active filter". Text: `"The list order is only known for the caches of the
  active filter."` The grid order exists only for the filtered caches.
- `start` is not a whole number from 1 to 100000. Text:
  `"Start at must be a whole number from 1 to 100000."`
- `step` is not a whole number from 1 to 100. Text:
  `"Step must be a whole number from 1 to 100."`

These two checks catch what the number fields let through anyway, e.g.
decimals or an empty field. A value counts as a whole number if
`tonumber(value)` is a number without a fractional part (`n % 1 == 0`).

After validation the values are always valid; read them with
`math.tointeger(tonumber(values.start))` and
`math.tointeger(tonumber(values.step))`.

Check the exact form API (field types, how `radio` options are given and
what value a `radio` returns) in the OpenSAK Lua API reference: F1 in the
macro editor, or `docs/macros/api.md` in the OpenSAK repository.

## Behaviour

1. **Check the API.** If `opensak.update` or `opensak.form` does not exist,
   show `"This macro needs a build of OpenSAK 1.22.0 or newer."` with
   `opensak.message(text, TITLE)` and stop.
2. **Show the form** (see above). Cancel means stop.
3. **Collect the caches** into a Lua list, loading only the fields needed
   (`user_sort`, plus `found_date` for the find-date order):
   - *Caches of the active filter:* `opensak.caches{ fields = { … } }`.
     Without filter keys or `all`, this iterates the active filter **in grid
     order**, which is what the "Order of the list" option relies on.
   - *All caches of the database:* `opensak.caches{ all = true, fields = { … } }`.
   - *Only caches that already have a user_sort:* the same as "All caches",
     then keep only those where `type(c.user_sort) == "number"`.
   - If the list is empty, show `"There are no caches to renumber."` and stop.
4. **Sort the list** according to `order`:
   - *Current user_sort:* ascending by `user_sort`; caches without one
     come last; ties are broken by cache code, so the result is the same on
     every run.
   - *Order of the list (grid):* keep the order `opensak.caches` returned.
     Do not sort.
   - *Find date, oldest first:* ascending by `found_date`; caches without a
     find date come last; ties are broken by cache code. Check the exact field
     name in the API reference (the SQL column is `found_date`).
5. **Assign numbers:** the first cache gets `start`, each next one the
   previous number plus `step`.
6. **Work out the changes** before writing anything: collect the caches
   whose `user_sort` actually changes. If there are none, show
   `"All <total> caches already had these numbers."` and stop without
   asking.
7. **Confirm** with `opensak.confirm(…)`:
   `"Renumber <changed> of <total> caches (<first>–<last>)?"`, e.g.
   `"Renumber 12 of 250 caches (1–250)?"` If the user answers No, stop
   without changing anything.
8. **Write** with `opensak.update(c.code, { user_sort = n })`, **only** for
   the caches from step 6.
9. **Report** with one `opensak.message(…, TITLE)`:
   `"<changed> of <total> caches renumbered (<first>–<last>)."`, e.g.
   `"12 of 250 caches renumbered (1–250)."`

The confirmation is the last chance to stop: there is no undo once the
numbers are written.

## Style

- Section separators made of dashed comment lines, one section per step:
  "Settings you can change", "1. Check the API", "2. Ask", "3. Collect",
  "4. Sort", "5. Number and write", "6. Report".
- Two-space indentation, `local` for every variable, no globals other than
  `opensak`.
- No unused helpers or variables.
- Comprehensive inline documentation, in English:
  - Every section starts with a comment that says what the step does and why.
  - Every setting and every function has a comment: purpose, parameters,
    return value.
  - Non-obvious lines get a comment explaining the reason, e.g. why the grid
    order is kept unsorted, why only changed caches are written, how ties are
    broken, why `start` and `step` are checked as whole numbers.
  - Comments explain intent; they do not repeat what the code plainly says.

## README

`README-renumber-usersort.md` is written in English Markdown for people who
use the macro, not for developers. It contains, in this order:

1. **Title and one-sentence summary:** what the macro does.
2. **Requirements:** OpenSAK 1.22.0 or newer (API 3). On the first run
   OpenSAK asks for permission to change the database.
3. **Installation:** copy `renumber-usersort.lua` into OpenSAK's macros
   folder.
4. **Usage:** how to start the macro, and a table of the four form fields
   (Which caches, Order, Start at, Step) with what each option does. Mention
   that the form remembers the last choices.
5. **Examples:** two short cases, e.g. repairing a find-number sequence
   (all caches with a user_sort, current order, start 1, step 1) and
   numbering the active filter in list order.
6. **Notes:**
   - Make a backup of the database first: there is no undo.
   - "Order of the list" works only with "Caches of the active filter".
   - Caches outside the chosen scope keep their `user_sort`, so duplicates
     with the new numbers are possible.
   - Only caches whose number changes are written.

The README describes only what the macro does as specified here; it must
not promise features from "Out of scope".

## Out of scope

- Other databases than the active one.
- Changing the user's filter or grid sort order.
- Undo. The README should advise making a backup of the database first.
- Caches outside the chosen scope keep their `user_sort`, even if that
  creates duplicates with the new numbers. The README must say so, e.g.
  for the "Caches of the active filter" scope.