# Guide for AI agents

This file is for AI coding agents (Claude Code, Codex, Copilot, Cursor, …)
that write or change macros in this repository. People are welcome to read
it too. [CONTRIBUTING.md](CONTRIBUTING.md) is the authority on the
repository's rules; this file adds what an agent needs to write a macro
that works and passes review.

## What this repository is

Community-shared Lua macros for [OpenSAK](https://github.com/OpenSAK-Org/OpenSAK),
an open-source geocache manager (successor to GSAK). A macro is a **Lua 5.4**
script that runs in a sandbox inside OpenSAK and reaches OpenSAK only through
the global `opensak` table.

## Use only the real API

The API reference is
[`docs/macros/api.md`](https://github.com/OpenSAK-Org/OpenSAK/blob/main/docs/macros/api.md)
in the OpenSAK repository (`main` = the stable release; `beta` has newer
functions). It is generated from OpenSAK's source and is the only source of
truth.

- **Use only functions, fields and keys that api.md lists.** Never invent an
  `opensak.*` function, a field name or a form key. If what the user wants
  can't be done with the API, say so instead of guessing.
- Each function says which API version added it ("Since API version N").
  Set `Requires-API` to the **lowest** version that covers every function
  the macro uses.
- Macros here must run on the **stable** OpenSAK release (see
  [Which OpenSAK version](CONTRIBUTING.md#which-opensak-version)). Don't
  use a function that only a beta has unless the user agrees that the macro
  then only works for beta users.
- The sections after the function list in api.md matter as much as the
  functions: *Filter keys*, *Forms*, *Cache fields*, *Database tables for
  macros*, *Changing caches*, *Web sites* and *Macro header*.
- Existing macros under [`macros/`](macros/) are good examples of the style
  wanted. Read one or two before writing a new one.

## Folder and files

One macro = one folder `macros/<name>/` with `<name>.lua` and `README.md`
(lowercase letters, digits and hyphens). Start from
[`template/my-macro/`](template/my-macro/) for the README layout. Write the
macro's code fresh from api.md rather than from the template's example
code. Full rules: [Folder layout](CONTRIBUTING.md#folder-layout).

The README says what the macro does, what it needs (API version,
permissions and why each one), how to use it, and has a `## Changes` section
with one line per version.

## The header

```lua
-- OpenSAK Macro
-- Name: Flag unfound easy traditionals
-- Author: (the user's name or nickname — ask, don't make one up)
-- Version: 1.0
-- Requires-API: 4
-- Description: One line saying what the macro does.
-- Permissions: none
-- Headless: no
```

- `Permissions`: comma-separated words from
  [the list in CONTRIBUTING.md](CONTRIBUTING.md#permissions), or `none`.
  Declare everything the code *can* do, not just what it usually does.
  (OpenSAK 1.23 adds `read-clipboard` for `opensak.get_clipboard()`; until
  CONTRIBUTING.md lists it, the repository check doesn't accept it.)
- `Network`: only if the macro calls `opensak.get_url()` — plain host names,
  comma-separated, no `https://`, paths or ports.
- `Headless: no` when the macro shows dialogs. From OpenSAK 1.23,
  `opensak run` (no window) then refuses the macro instead of failing
  halfway; older versions ignore the line, so it is always safe to add.
- The header approves nothing. OpenSAK still asks the user before a macro
  writes to a database, touches a folder or contacts a web site.

## Rules for the macro

These come from testing AI-written macros. Follow them unless the user
clearly asks for something else.

- **Read-only by default.** Only change the database if the user clearly
  asked for it. When the macro changes caches: first find them all, then
  ask with `opensak.confirm()`, then make every change inside
  `opensak.transaction(function() ... end)` (all or nothing, and much
  faster).
- **Say which caches.** Decide whether the macro works on the *active
  filter* (what the user sees in the list) or the *whole database*, and say
  so in the confirm question and the final message, e.g. "Whole database:
  set the user flag on 37 unfound caches with a parking waypoint?". "All
  caches" means the whole database; "these / my list / the current caches"
  means the active filter. If unclear, ask the user.
- **Skip caches that are already as wanted** (e.g. already flagged) and
  count them separately, so the numbers in the messages are true.
- **Cancel means no changes.** If the user presses Cancel in a progress
  window or a form, stop at once, change nothing and say so. Never go on
  with a partial result.
- **Deleting caches can't be undone** inside OpenSAK. Always confirm first
  and say how many.
- **Archived and disabled caches:** decide whether they belong in the result
  (for "to do" or "to find" tasks they usually don't; for statistics and
  exports they often do), and say in the README which you chose.
- **Missing data is `nil`.** Check before use (`if c.hint then`), and handle
  `opensak.current()` returning nil (no cache selected) with a message.
- **Locked caches are not protected from macros.** Skip them (`locked =
  false`) unless the user wants otherwise.
- **Never contact Geocaching HQ's sites** (geocaching.com, coord.info,
  groundspeak.com and the others in
  [Network](CONTRIBUTING.md#network)). OpenSAK blocks them, and the terms of
  use don't allow it. Don't suggest scraping them either.

## Things AI-written macros often get wrong

- **Exact names.** Cache types, waypoint types, log types and containers
  have fixed spellings (api.md, *Cache fields* and
  `opensak.waypoint_types()` / `opensak.cache_types()`). Don't guess: e.g.
  parking is `Parking Area` *or* `Parking`, so match both. Match waypoints on
  their type, not their prefix.
- **`opensak.filter{}` returns 0 and leaves the list unchanged** when nothing
  matches (`restore_filter()` and `filter_profile()` too). Check the return
  value; `opensak.count()` afterwards would count the old list.
- **`opensak.caches{}` without filter keys** gives the active filter; with
  filter keys it searches the whole database. Pass `fields = {...}` in loops
  over many caches.
- **Many caches plus their waypoints, logs or attributes: use one SQL
  query** (`opensak.sql`), not one `opensak.waypoints()` / `opensak.logs()`
  call per cache. SQL column names differ from the Lua field names,
  booleans are `0`/`1`, rows with `parent_gc_code IS NOT NULL` are
  waypoints rather than caches, and SQL always reads the whole database —
  limit to the active filter with a set built from `opensak.codes()`. See
  *Database tables for macros* in api.md.
- **Forms: an unknown key in a field is an error.** Each field type takes
  only its own keys (e.g. `number` has no `required`). Use `buttons = {}`
  when the fields hold their own buttons. See *Forms* in api.md.
- **Progress windows** only for slow work (a call per cache, web requests,
  many files), not for a loop over rows `opensak.sql()` already returned.
- **Text:** Lua's `string.upper/lower/sub` break on æ ø å ä é — use
  `opensak.text.*`. Lua patterns aren't regular expressions — use
  `opensak.re.*` (Python syntax) for real regex.
- **The sandbox** has Lua's `string`, `table`, `math`, `utf8`, `coroutine`
  and `os.time/os.date/os.clock` only. There is no `io`, `require`, `load`,
  `dofile`, `debug`, `package` or other `os` functions. Use `opensak.*` for
  files, `opensak.settings` for settings kept between runs.
- **The user's own geocaching name isn't available** to macros on the
  current stable release. To find the user's own logs, ask once with
  `opensak.input()`, keep it with `opensak.settings`, and match `finder`
  case-insensitively. The cache fields `found`, `dnf` and `owned` already
  refer to the user.

## Testing

You usually can't run OpenSAK yourself, so make testing easy for the user:

- If OpenSAK is running on the same machine, `opensak --run-macro
  macros/<name>/<name>.lua` runs the macro in it and prints its output and
  Lua errors (`file.lua:12: message`) — see
  [Running macros from an editor](https://github.com/OpenSAK-Org/OpenSAK/blob/main/docs/macros/run-from-editor.md).
  Dialogs still come up in OpenSAK for the user to answer.
- **Macros that change data:** ask the user to test on a copy of their
  database, not their real one.
- Tell the user exactly what to check: which cache to select, what the
  dialogs ask, and what the result should be.

## Pull requests

- **One macro per pull request**, and no files outside its folder. Don't
  touch `.github/`, `scripts/` or `macro-owners.json`; a maintainer handles
  ownership.
- **Every change to the `.lua` file needs a higher `Version`** and a new line
  in the README's `## Changes`.
- **No personal data** in the macro or example files: no account names, home
  coordinates, log texts or databases.
- **Ports of GSAK macros** need the original author's permission and credit
  in the README — see [Porting a GSAK macro](CONTRIBUTING.md#porting-a-gsak-macro).
- Everything here is MIT-licensed. Only submit code the user is allowed to
  publish under that license.
- The automatic check is described in
  [Automatic checks](CONTRIBUTING.md#automatic-checks). If it fails, fix the
  cause and push again; don't work around it.
