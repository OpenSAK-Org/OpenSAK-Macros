# Demo database

Creates a new OpenSAK database full of synthetic, anonymous caches, finds and
logs. Use it to try macros, filters and reports, take screenshots, or
reproduce a bug without sharing your own database.

This is a Lua port of OpenSAK's developer tool
[`tools/demo_db/make_demo_db.py`](https://github.com/OpenSAK-Org/OpenSAK/tree/main/tools/demo_db).
Unlike the script, it runs inside OpenSAK and needs no developer install.

## What it needs

- OpenSAK with macro API version 5 or newer (OpenSAK 1.23.0)
- Permissions: `write` — it creates a new database and adds the caches and
  logs to it. OpenSAK asks you once before the first change. Your existing
  databases are not changed.
- Optional: OpenSAK's boundary data (the data **Update location** uses), for
  the land check and the country/state names.

## How to use it

1. Run the macro from **Macros → Macro manager…**.
2. Fill in the form:

   | Field | Default | Meaning |
   |---|---|---|
   | Database name | `OpenSAK_Demo` | Name of the new database. Must not exist yet. It is created in OpenSAK's default database folder and added to the database list. |
   | Number of caches | 5000 | How many caches to create. |
   | Found by the demo user | 2000 | How many of them the demo user has found. |
   | Demo user name | `DemoCacher` | Finder name of the demo user's own logs. |
   | Centre (home) | the active centre point | Home of the demo cacher, in any coordinate format OpenSAK reads. Most caches and finds are around it. |
   | Radius | 25 km | Half of the caches lie within this distance of the centre. |
   | Only on land, with country and state | on | Look every point up in OpenSAK's boundary data. |
   | Random seed | 20261017 | The same seed, settings, reference date and boundary data give the same database. |
   | Reference date | today | "Today" of the demo data: no hidden, found or log date is later. |
   | Open the new database when done | on | Off: OpenSAK stays on the database you started from. |

   The form remembers your last values (except the name and the date).
3. A progress window first places the caches, then writes them. Cancel while
   placing and nothing is created. Cancel while writing and the new database
   stays, but empty: delete it in **File → Manage databases…** if you don't
   need it.

5000 caches with the land check take about a minute.

It also runs without a window, e.g.

```
opensak run demo-db.lua --yes --allow-write --arg name=Demo_Berlin --arg center="N52 31.200 E013 24.000" --arg radius=40
```

## What it contains

- **Caches** around the centre, worldwide: the further away, the fewer. With
  the defaults about half lie within 25 km, ~80 % within 100 km and ~4 %
  beyond 500 km. Realistic mixes of cache types, containers, D/T, hidden
  dates (2001 to the reference date, more in recent years),
  archived/disabled state, premium flag, favourite points, find counts,
  elevation, hints and made-up owners with owner ids.
- **Finds** by the demo user: a caching career from 2009, mostly near the
  centre, the rest on trips, more on weekends, some FTFs and DNFs.
- **Logs**: a few `Found it` logs by made-up finders per cache, the demo
  user's own `Found it`/`Attended`/`Didn't find it` logs, and `Archive` logs.
  OpenSAK calculates log counts and last log dates itself.

Everything is synthetic: GC codes, cache names, owner and finder names, owner
ids, hints, descriptions and log texts are generated, and coordinates are
random points around the centre. No real geocaching data is read or copied.

## Land check and country/state

With the land check on, each point is looked up in OpenSAK's boundary data:
points in the sea are drawn again, and country and state come from the
boundaries. Where the boundary data has no state for a point, the cache gets
a country only. Counties are left empty on purpose, so the result doesn't
depend on which county data you have installed.

Without boundary data the macro says so and still runs, but caches can lie
in the sea and have no country/state. With a centre far out at sea a few
caches can end up in the sea anyway.

## Differences from the Python script

- The same seed gives the same database every time you run the macro, but
  **not** the same database as `make_demo_db.py`: Lua's random generator
  differs from Python's. Workflows that depend on the script's exact output
  should keep using the script.
- It writes into OpenSAK's default database folder and adds the database to
  the list, rather than to a file path of your choice.
- The "today" of the data is the reference date (default: today) instead of
  the script's fixed 2026-10-01; enter 2026-10-01 to match the script's dates.
- A point inside a country is taken even when it has no state, instead of
  trying again for one: retrying pushes caches away from home wherever the
  boundary data has no states.
- Owner ids are one per owner rather than one per cache.

## Changes

- 1.0 — first version
