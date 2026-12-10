# Global Replace

Changes one field of many caches at once (text, number, date or yes/no):
replace the whole value, replace a piece of text, add text at the start or
end, or clear the field.

## Requirements

- OpenSAK 1.22.0 or newer (macro API 4).
- On the first run OpenSAK asks for permission to change the database.

## Installation

Copy `global-replace.lua` into OpenSAK's macros folder.

## Usage

Start the macro from OpenSAK's macro list. A form asks what to change:

| Field | What it does |
|---|---|
| **Which caches** | *Caches of the active filter*: the caches the list shows now. *Selected caches*: only the rows you selected in the list. *All caches of the database*: every cache, whatever the filter shows. |
| **Field** | The field to change. Text: User data 1–4, User note, Macro sort, Name, Country, State, County. Numbers: User sort, Difficulty, Terrain, Elevation. Dates: Hidden date, Found date, DNF date. Yes/no: User flag, Macro flag, Locked, Found, DNF, FTF, Watch. The custom fields of the database are listed too, as `Custom: <name>`. |
| **Action** | *Replace the whole value*: the field gets the text from "Replace with". *Replace text*: every occurrence of "Find" is replaced with "Replace with". *Replace text (regular expression)*: the same, but "Find" is a regular expression. *Add at the start* / *Add at the end*: the text is added before or after the current value. *Clear the field*: the field is emptied (a yes/no field is set to *no*). |
| **Find** | The text (or regular expression) to look for. Only used by the two "Replace text" actions. |
| **Replace with / Text** | The new text. With "Replace text" it may be empty, which removes the text found. |
| **Match case** | If checked, "Find" must match upper and lower case exactly. Only used by the two "Replace text" actions. |

The form only enables the inputs the chosen action needs, and it remembers
your choices for the next run.

Every action works on the value as text, and the result is turned back into
the field's type:

| Type | Shown as | Accepted as result |
|---|---|---|
| Text | the text | any text |
| Whole number (User sort) | `12` | a whole number |
| Number (Difficulty, Terrain, Elevation) | `3.5` | a number; Difficulty and Terrain only 1 to 5 in steps of 0.5 |
| Date | `2026-10-06` | e.g. `2026-10-06` or `06.10.2026`; always saved as `2026-10-06` |
| Yes/no | `yes` / `no` | `yes`/`no`, `true`/`false`, `1`/`0`, in any case; empty means *no* |

An empty result empties the field. With *Replace the whole value* the form
checks right away that the text fits the field.

Before anything is written, the macro tells you how many caches would change
and shows a few examples (`GC12345: "todo" → "planned"`). Answer **No** to
stop without changing anything.

## Examples

- **Rename a tag:** Which caches = *All caches of the database*, Field =
  *User data 1*, Action = *Replace text*, Find = `todo`, Replace with =
  `planned`.
- **Mark some caches:** select the rows in the list, then Which caches =
  *Selected caches*, Field = *User data 2*, Action = *Replace the whole
  value*, Replace with = `tour 2026`.
- **Regular expression:** Field = *Macro sort*, Action = *Replace text
  (regular expression)*, Find = `^(\d+)$`, Replace with = `#\1`. A value
  that is only a number, e.g. `42`, becomes `#42`.
- **Set the user flag:** Which caches = *Caches of the active filter*,
  Field = *User flag*, Action = *Replace the whole value*, Replace with =
  `yes`.

## Notes

- Make a backup of the database first: there is no undo.
- Regular expressions use Python syntax; `\1` in "Replace with" inserts the
  first capture.
- Only caches whose value changes are written.
- Name, Country, State, County, Difficulty, Terrain and Hidden date come
  from imports: the next import overwrites them again unless the cache is
  locked.
- Name can never be emptied: "Clear the field" is refused for it, and a
  cache whose name a replacement would empty is left out (the confirmation
  says how many).
- A result that is not a valid number, date or yes/no value is not written;
  the confirmation says how many caches are left out.
- Each field is changed on its own: e.g. setting Found does not set the
  Found date.
