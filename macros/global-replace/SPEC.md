# Spec: OpenSAK macro "Global Replace"

Write an OpenSAK Lua macro that follows this spec exactly. The output is two
files: `global-replace.lua`, valid Lua 5.4, and
`README-global-replace.md`, which describes the macro for its users (see
"README").

If one of these files already exists, change it as little as possible: make
only the changes this spec requires and keep everything else as it is
(wording, order, formatting, comments). Do not rewrite or reformat parts that
already meet the spec.

## Goal

Change one field of many caches at once, like GSAK's Global Replace.
The user picks the caches (active filter, selected rows or the whole
database), the field (a built-in field or a custom field, of type text,
number, date or yes/no), and what to do with it: replace the whole value,
replace a piece of text (plain or regular expression), add text at the start
or end, or clear the field. Every action works on the value as text; the
result is converted back to the field's type (see "Field types"). All of it
is asked in a form every time the macro runs. Typical use: tidy up a user
data field (e.g. rename the tag "todo" to "planned" everywhere), mark a set
of caches by writing the same text into a field, set the user flag of many
caches, or correct a year in the found dates.

## Header

The file starts with exactly these comment lines (the OpenSAK macro header):

```lua
-- OpenSAK Macro
-- Name: Global Replace
-- Author: FriedrGo
-- Version: 0.1
-- Requires-API: 4
-- Description: Replaces, adds or clears the value of one field of many caches at once
-- Permissions: write
-- Headless: no
```

Then an empty comment line (`--`) and a short "How it works" comment
describing the steps below.

- `Requires-API: 4`: every function used exists in API 4
  (`opensak.date.parse` and `opensak.date.format` since 2, `opensak.form`
  and `opensak.update` since 3, the `all` option of `opensak.caches` since
  3, `opensak.re.escape` since 3, the fields `macro_sort` and `macro_flag`,
  `opensak.custom_fields` and the `custom` key of `opensak.update` since 4).
- `Permissions: write`: the macro changes cache data with `opensak.update`.
- No `Network` line: the macro does not contact any web site.

## Settings

At the top, in a "Settings you can change" section:

- `local TITLE = "Global Replace"`: the title of the form and of every
  message box.
- `local EXAMPLES = 3`: how many example changes ("old" → "new") the
  confirmation shows.
- `local FIELDS`: the list of fields the user can choose, in form order. Each
  entry has the label shown in the form, how the field is read and written,
  and its type (see "Field types"; `text` when left out):

  | Label | Cache field | Type | Limits |
  |---|---|---|---|
  | User data 1 | `user_data[1]` | text | |
  | User data 2 | `user_data[2]` | text | |
  | User data 3 | `user_data[3]` | text | |
  | User data 4 | `user_data[4]` | text | |
  | User note | `note` | text | |
  | Macro sort | `macro_sort` | text | |
  | Name | `name` | text | `required` |
  | Country | `country` | text | |
  | State | `state` | text | |
  | County | `county` | text | |
  | User sort | `user_sort` | integer | |
  | Difficulty | `difficulty` | real | `min = 1`, `max = 5`, `step = 0.5` |
  | Terrain | `terrain` | real | `min = 1`, `max = 5`, `step = 0.5` |
  | Elevation | `elevation` | real | |
  | Hidden date | `hidden` | date | |
  | Found date | `found_date` | date | |
  | DNF date | `dnf_date` | date | |
  | User flag | `user_flag` | boolean | |
  | Macro flag | `macro_flag` | boolean | |
  | Locked | `locked` | boolean | |
  | Found | `found` | boolean | |
  | DNF | `dnf` | boolean | |
  | FTF | `ftf` | boolean | |
  | Watch | `watch` | boolean | |

  Only fields that `opensak.update` can write are offered. Fields that every
  import refreshes (Available, Archived, Premium, Favourite points, Find
  count) are left out on purpose: a change would not last. Adding or
  removing an entry here must be the only change needed to offer another
  built-in field.

  The Name entry is marked `required = true`: a cache must always have a
  name, and `opensak.update` cannot clear `name` with `false`. A required
  field is never emptied (see the form check and steps 5–7). Any other
  entry can be marked the same way.

  Custom fields are not listed here: they differ per database, so the
  macro reads them when it runs (see "Custom fields").

## Field types

Every action works on the value as text and the result is converted back
to the field's type. The text form and the accepted results are:

| Type | Text form of the old value | Result accepted as | Written as |
|---|---|---|---|
| `text` | the text | any text | the text |
| `integer` | e.g. `12` | a whole number, e.g. `12` or ` 12 ` | an integer (`math.tointeger`) |
| `real` | e.g. `3.5`, a whole value without decimals (`3`), at most 10 significant digits | a finite number; with `min`, `max` and `step` only those values (e.g. 1–5 in steps of 0.5) | a number |
| `date` | `YYYY-MM-DD` | anything `opensak.date.parse(text)` understands, e.g. `2026-10-06` or `06.10.2026` | `YYYY-MM-DD`, made with `opensak.date.format(t, "%Y-%m-%d")` |
| `boolean` | `yes` or `no` | `yes`/`no`, `true`/`false`, `1`/`0`, any case, spaces around ignored; `""` counts as `no` | `true` or `false` |

- A missing old value (`nil`) has the text form `""`; for a boolean it is
  `no`.
- An empty result (`""`) of a `text`, `integer`, `real` or `date` field
  clears the field: it is written as `false`. For a `boolean` field it means
  `no`, so "Clear the field" sets a yes/no field to `no`.
- A result that does not convert is not written: that cache is left out and
  counted (see step 5). E.g. "Add at the end" on a date, or `6` for
  Difficulty.
- Whether a value changes is decided on the text form: the converted result
  is turned back into its text form and compared with the old text form.
  So `3.50` written into a field holding `3.5` is no change.

The macro has one function that gives the text form of a value and one that
converts a result back (returning `nil` when it does not convert), both
driven by the field's type and limits.

## Custom fields

After the check of the API (step 1), read the custom fields of the active
database with `opensak.custom_fields()`. Every field is offered in the
`field` choice as `Custom: <name>`, after the entries of `FIELDS`, in the
order `opensak.custom_fields()` returns them. The prefix keeps their labels
apart from the built-in fields, even if a custom field has the same name as
one.

- The custom field's `type` gives the field type: `string` is `text`;
  `integer`, `real`, `date` and `boolean` are the same as in "Field types".
  A custom field of any other type is not offered.
- If the database has no custom fields, the choice lists only `FIELDS`.
  This is not an error.
- A remembered `field` value that is no longer an option (e.g. a custom
  field that was deleted, or the macro runs on another database) falls back
  to the first option; the form does this itself when the value is not in
  the options. Check this in the API reference.
- Read a custom field's value as `c.custom[name]`, loading the field
  `custom` in `opensak.caches`. A cache nobody set the field for has the
  field's default, which may be `nil`.
- Write it with `opensak.update(c.code, { custom = { [name] = value } })`,
  which changes only that one custom field.

## The form

Show one `opensak.form{ title = TITLE, remember = true, fields = { … } }`.
With `remember = true` the form starts with the user's choices from the last
run. The values the user entered are stored per macro file and are the
defaults of the next run; that is what `remember = true` does. Do not store
them a second time with `opensak.settings`. If the user cancels (the form
returns `nil`), stop without changing anything.

| id | type | Label | Options / limits | Default |
|---|---|---|---|---|
| `scope` | `radio` | Which caches | `Caches of the active filter`, `Selected caches`, `All caches of the database` | `Caches of the active filter` |
| `field` | `choice` | Field | the labels of `FIELDS`, then `Custom: <name>` for each custom field | `User data 1` |
| `mode` | `radio` | Action | `Replace the whole value`, `Replace text`, `Replace text (regular expression)`, `Add at the start`, `Add at the end`, `Clear the field` | `Replace text` |
| `find` | `text` | Find | | empty |
| `replace` | `text` | Replace with / Text | | empty |
| `case` | `checkbox` | Match case | | unchecked |

All six actions are offered for every field type; the conversion decides
per cache whether the result can be written.

`mode` has an `on_change` that enables only the fields the chosen action
uses, so the form stays clear:

| Action | `find` | `replace` | `case` |
|---|---|---|---|
| Replace the whole value | off | on | off |
| Replace text | on | on | on |
| Replace text (regular expression) | on | on | on |
| Add at the start / Add at the end | off | on | off |
| Clear the field | off | off | off |

Because `remember = true` calls `on_change` for remembered values when the
form opens, the enabled fields are right from the start.

The form needs a `validate = function(f, button) … end` that returns an
error text (keeping the form open) when:

- `scope` is "Selected caches" but `opensak.selected()` is empty. Text:
  `"No caches are selected in the list."`
- the action is "Replace text" or "Replace text (regular expression)" and
  `find` is empty. Text: `"Enter the text to find."`
- the action is "Replace text (regular expression)" and `find` is not a
  valid regular expression, tested with
  `pcall(opensak.re.match, "", pattern)`. Text:
  `"The regular expression is not valid: <error>"`. Checking here lets the
  user fix the pattern without losing the other inputs.
- the action is "Replace the whole value", "Add at the start" or "Add at the
  end" and `replace` is empty. Text: `"Enter the text to write."` (To empty
  a field, the user chooses "Clear the field", which makes the intent
  explicit.)
- the action is "Replace the whole value" and `replace` does not convert to
  the chosen field's type. Text: `"<field label> needs <hint>."`, where the
  hint is:
  - `integer`: `a whole number like 12`
  - `real` with limits: `a number from <min> to <max> in steps of <step>`
  - `real` without limits: `a number like 3.5`
  - `date`: `a date like 2026-10-06`
  - `boolean`: `yes or no`

  e.g. `"Found date needs a date like 2026-10-06."` The value is the same
  for every cache, so it can be checked before anything else.
- the action is "Clear the field" and the chosen field is `required`. Text:
  `"<field label> cannot be emptied."`, e.g. `"Name cannot be emptied."`

Check the exact form API (field types, how `radio` and `choice` options are
given, what value they return, and `on_change` / `set_enabled`) in the
OpenSAK Lua API reference: F1 in the macro editor, or `docs/macros/api.md`
in the OpenSAK repository.

## Behaviour

1. **Check the API.** If `opensak.update`, `opensak.form`,
   `opensak.re.escape` or `opensak.custom_fields` does not exist, show
   `"This macro needs a build of OpenSAK 1.22.0 or newer."` with
   `opensak.message(text, TITLE)` and stop (`return`).
2. **Show the form** (see above), with the field options built from
   `FIELDS` and the custom fields (see "Custom fields"). Cancel means stop.
3. **Collect the caches** into a Lua list, loading only the field needed
   (`user_data` for the user data fields, `custom` for a custom field,
   otherwise the field's own name):
   - *Caches of the active filter:* `opensak.caches{ fields = { … } }`.
   - *Selected caches:* `opensak.caches{ codes = opensak.selected(), fields = { … } }`.
   - *All caches of the database:* `opensak.caches{ all = true, fields = { … } }`.
   - If the list is empty, show `"There are no caches to change."` and stop.
4. **Compute the new value** of every cache. The old value is the field's
   text form (see "Field types").
   - *Replace the whole value:* the new value is `replace`.
   - *Replace text:* every occurrence of `find`, matched literally. Build the
     pattern with `opensak.re.escape(find)`, and pass the replacement as a
     function that returns `replace`, so backslashes in `replace` are not
     read as capture references.
   - *Replace text (regular expression):* `opensak.re.replace(old, find, replace)`;
     here `\1` or `\g<name>` in `replace` insert captures (Python syntax).
   - *Match case* unchecked: put `(?i)` in front of the pattern in both
     replace modes.
   - *Add at the start / at the end:* `replace .. old` / `old .. replace`.
   - *Clear the field:* the new value is `""`.
   - Convert the new text to the field's type (see "Field types").
   - Wrap the whole computation in `pcall`: a regular expression call may fail
     at run time (e.g. its 2 s limit). Then show
     `"The replacement failed: <error>"` and stop. Nothing has been written
     at that point.
5. **Work out the changes** before writing anything: collect the caches
   whose value actually changes (the text form of the converted result ≠ the
   old text form). Two kinds of caches are left out and counted instead:
   - *Not valid:* the new text does not convert to the field's type.
   - *Cannot be emptied:* the field is `required` and the result is empty.
     Only "Replace text" and "Replace text (regular expression)" can produce
     that, e.g. when Find matches the whole name.

   The sentences for left-out caches are
   `"<n> caches are left out because the result is not a valid <kind>."`
   and `"<n> caches are left out because <field label> cannot be emptied."`,
   each only when its count is above 0. The kind is `whole number`
   (`integer`), `number` (`real` without limits), `number from <min> to
   <max> in steps of <step>` (`real` with limits), `date` or `yes/no value`.
   If no cache is left to change, show
   `"None of the <total> caches would change."`, followed by those sentences,
   and stop without asking.
6. **Confirm** with `opensak.confirm(…)`:
   `"Change <field label> of <changed> of <total> caches?"`, followed by up to
   `EXAMPLES` lines `<code>: "<old>" → "<new>"` with the text forms (an
   empty value shown as `(empty)`), e.g.
   `"Change User data 1 of 12 of 250 caches?\n\nGC12345: \"todo\" → \"planned\""`.
   If caches were left out in step 5, add the sentences from step 5 as last
   lines. If the user answers No, stop without changing anything.
7. **Write** inside one `opensak.transaction(function() … end)`, **only** for
   the caches from step 5, the converted value: much faster for many caches,
   and undone completely if an error occurs. An empty new value is written
   as `false`, which clears the field. This applies to every field,
   built-in and custom alike; a `boolean` field gets `false` for `no`, and a
   `required` field never gets an empty value, because of the form check and
   step 5.
   - User data: `opensak.update(c.code, { user_data = { [n] = value } })`,
     which changes only that one user data field.
   - Custom field: `opensak.update(c.code, { custom = { [name] = value } })`.
   - Every other field: `opensak.update(c.code, { [field] = value })`.
8. **Report** with one `opensak.message(…, TITLE)`:
   `"<field label> changed in <changed> of <total> caches."`, e.g.
   `"User data 1 changed in 12 of 250 caches."` If caches were left out in
   step 5, add the sentences from step 5.

The confirmation is the last chance to stop: there is no undo once the
values are written.

## Style

- Section separators made of dashed comment lines, one section per step:
  "Settings you can change", "Small helpers", "1. Check the API", "2. Ask",
  "3. Collect", "4. Compute", "5. Confirm", "6. Write", "7. Report".
- Two-space indentation, `local` for every variable, no globals other than
  `opensak`.
- No unused helpers or variables.
- Comprehensive inline documentation, in English:
  - Every section starts with a comment that says what the step does and why.
  - Every setting and every function has a comment: purpose, parameters,
    return value.
  - Non-obvious lines get a comment explaining the reason, e.g. why the
    plain-text replacement uses a function, why `(?i)` is put in front, why
    `nil` counts as `""` (or `no`), why an empty value is written as `false`,
    why user data is written as `{ [n] = value }`, why custom fields get the
    `Custom:` prefix, why a `required` field is never emptied, why a change
    is decided on the text form, why results that do not convert are left
    out instead of stopping the macro, why everything is computed before
    the first write, why the writes run in a transaction.
  - Comments explain intent; they do not repeat what the code plainly says.

## README

`README-global-replace.md` is written in English Markdown for people who
use the macro, not for developers. It contains, in this order:

1. **Title and one-sentence summary:** what the macro does.
2. **Requirements:** OpenSAK 1.22.0 or newer (API 4). On the first run
   OpenSAK asks for permission to change the database.
3. **Installation:** copy `global-replace.lua` into OpenSAK's macros folder.
4. **Usage:** how to start the macro, and a table of the form fields (Which
   caches, Field, Action, Find, Replace with, Match case) with what each
   option does. Mention that the form remembers the last choices, that the
   Field list also shows the database's custom fields as `Custom: <name>`,
   and that the confirmation shows a few example changes. Then a short
   table of how numbers, dates and yes/no fields are shown and which
   results they accept (see "Field types").
5. **Examples:** four short cases: renaming a tag in User data 1 with
   "Replace text"; writing a fixed text into User data 2 of the selected
   caches with "Replace the whole value"; a regular expression, e.g. find
   `^(\d+)$`, replace with `#\1`; and setting the User flag of the active
   filter's caches with "Replace the whole value" and `yes`.
6. **Notes:**
   - Make a backup of the database first: there is no undo.
   - Regular expressions use Python syntax; `\1` inserts the first capture.
   - Only caches whose value changes are written.
   - Name, Country, State, County, Difficulty, Terrain and Hidden date come
     from imports: the next import overwrites them again unless the cache is
     locked.
   - Name can never be emptied: "Clear the field" is refused for it, and a
     cache whose name a replacement would empty is left out (the
     confirmation says how many).
   - A result that is not a valid number, date or yes/no value is not
     written; the confirmation says how many caches are left out.
   - Each field is changed on its own: e.g. setting Found does not set the
     Found date.

The README describes only what the macro does as specified here; it must
not promise features from "Out of scope".

## Out of scope

- Other databases than the active one.
- Changing the user's filter or grid sort order.
- Undo. The README should advise making a backup of the database first.
- Coordinates, the description, logs and waypoints, and the fields every
  import refreshes (Available, Archived, Premium, Favourite points, Find
  count).
- Arithmetic on numbers or dates (e.g. "add 1", "one day later"): numbers
  and dates are changed as text only.
- Keeping related fields in step (e.g. Found and Found date).
- Creating or deleting custom fields.
- Changing more than one field per run.
