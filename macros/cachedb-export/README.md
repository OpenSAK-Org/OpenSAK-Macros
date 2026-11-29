# Export to CacheDB (beta)

> **🧪 Beta version.** This macro is new and still being tested with
> CacheDB. Check the result on your phone before you rely on it, keep
> your GSAK or OpenSAK data as the master copy, and see the
> [known issue with large databases](#large-databases-known-issue).
> Please report problems (see the repository's README).

Writes OpenSAK databases as a GSAK backup ZIP that the Android app
CacheDB can import, so you can take your caches offline on your phone:
logs, waypoints, corrected coordinates, user notes, attributes and custom
fields included.

> **Version 0.1 (beta) — needs OpenSAK 1.24 (macro API 6).** The macro uses
> `opensak.zip_files()`, which OpenSAK 1.24 adds. It does not run before
> the first 1.24 beta.

CacheDB imports GSAK backups: a ZIP with one folder per database, each
holding a `sqlite.db3` in GSAK's layout. This macro writes exactly that
([OpenSAK issue #1401](https://github.com/OpenSAK-Org/OpenSAK/issues/1401)):

```
CacheDB.zip
├── My caches/sqlite.db3
└── Archive/sqlite.db3
```

GSAK's own backups also hold `GSAKValid.txt` and `GsakData.txt`. CacheDB
no longer needs them to import a backup, so the macro leaves them out.

## What it needs

- OpenSAK 1.24 or newer (macro API 6)
- Permissions: `write-files`

Each database is written in turn to the macro's own database
(`opensak.macro_db()`), a file `cachedb-export.db3` next to the macro
file, and added to the ZIP as `<database>/sqlite.db3` before the next
database replaces it. The macro's folder must be writable for macros
(**Settings → Folder permissions**, or allow it when OpenSAK asks), and
so must the folder the ZIP goes to. The databases you export are only
read; nothing in them is changed.

The ZIP is built in OpenSAK's temp folder (`cachedb-export-work.zip`) and
moved to the folder you chose only when it is complete. A cancelled or
failed run leaves no half-finished ZIP there, and an existing ZIP stays as
it was.

## How to use it

1. Run the macro from **Macros → Macro manager…**.
2. Choose the settings (remembered for the next run):
   - **Databases**: the databases to put into the ZIP. The active database
     is ticked the first time.
   - **Active database: only the caches of the active filter**: off exports
     every cache; on exports only the caches the active filter shows. Other
     databases are always exported in full.
   - **Logs per cache**: the newest logs to keep per cache. `0` keeps all
     of them. A lower number makes the ZIP a lot smaller.
   - **Export custom fields**: writes the custom fields to GSAK's `Custom`
     table.
   - **Save ZIP in** and **ZIP file name**: where the ZIP goes; OpenSAK's
     temp folder by default. `{date}` in the name becomes today's date,
     e.g. `CacheDB {date}.zip`.
   - **Replace an existing ZIP**: off stops with an error if the file
     exists, before anything is exported.
3. When it is done, the macro output shows the path of the ZIP and how
   many rows went into each table.
4. Copy the ZIP to the phone and import it in CacheDB.

**Without the GUI:** the macro is marked `Headless: yes`, so it can run
from the command line. Give the settings with `--arg`. With `--yes`, a
setting you leave out takes its remembered value or the default:

```
opensak run cachedb-export.lua --allow-folder "<macros folder>" --allow-folder "D:/Phone" --db "My caches" --arg databases="My caches" --arg folder="D:/Phone" --arg file_name="CacheDB {date}.zip" --yes
```

A run without a window can't ask about folders: approve the macro's
folder (for `cachedb-export.db3`) and the ZIP's folder in **Settings →
Folder permissions**, or pass each with `--allow-folder`. OpenSAK's temp
folder, the default for the ZIP, needs no approval.

- `databases`: the database names, separated by commas (default: the
  active database). A name that contains a comma can't be given this way.
- `active_filter`: `no` (default) or `yes`, as in the form
- `max_logs`: the newest logs kept per cache; `0` (default) keeps all
- `custom_fields`: `yes` (default) or `no`
- `folder`: the folder for the ZIP (default: OpenSAK's temp folder)
- `file_name`: the ZIP's name (default `CacheDB.zip`); `{date}` = today
- `overwrite`: `yes` (default) replaces an existing ZIP

### Large databases (known issue)

The caches are exported in batches of 2000, with a progress bar you can
cancel. A cancelled export writes no ZIP.

> **⚠️ Known issue in version 0.1: the work database only grows.** Every
> database is written to the same work file (`cachedb-export.db3`), and
> that file never gets smaller: when a smaller database follows a larger
> one, the space the larger one used stays in the file as empty pages.
> So the file keeps the size of the largest database exported so far,
> also from earlier runs, and **every database after it goes into the ZIP
> at that size**. Several databases together can pass the 4 GB limit of
> a ZIP although they are much smaller (*"the files are larger than 4 GB
> together"*). The empty pages are not cleared either, so they can still
> hold data of the earlier database.
>
> Macros can't shrink the file yet (OpenSAK doesn't let them run
> `VACUUM` on it). Until then:
> - Export large databases on their own, one per ZIP, or with fewer
>   **Logs per cache**.
> - In a ZIP with several databases, put only small ones together.
> - To start again with a small file, close OpenSAK and delete
>   `cachedb-export.db3` next to the macro file; the next run creates it
>   again.

## What is exported

| GSAK table | Filled from |
|---|---|
| `Caches` | cache data, found/DNF/FTF, status, favourite points, user-note flag |
| `CacheMemo` | descriptions, URL, hints, user note |
| `Corrected` | corrected coordinates from the user note |
| `Attributes` | attributes |
| `Logs`, `LogMemo` | logs (all, or the newest *n* per cache) |
| `Waypoints`, `WayMemo` | additional waypoints |
| `Custom`, `CustomLocal` | custom fields: one column per field, and their definitions (`Custom` has a row per cache even without custom fields, as in GSAK) |
| `CacheImages`, `LogImages` | created, left empty (OpenSAK keeps no images) |
| views `CachesAll`, `LogsAll`, `WayAll` | GSAK's views; CacheDB reads a cache's logs from `LogsAll` |

The tables are the same as in the [GDAK export](../gdak-export/README.md),
with GSAK's own table definitions. Corrected coordinates are stored the
GSAK way: the cache's coordinates are the corrected ones, with
*HasCorrected* set, and the posted ones are in *LatOriginal*/*LonOriginal*
and in the `Corrected` table.

Custom fields get the field's default for a cache nobody set. All of
them, global ones included, are written as local fields (`CustomLocal`),
since a backup carries no GSAK settings.

The folder names in the ZIP are the database names, without characters a
folder can't have (`\ / : * ? " < > |`).

## Back into OpenSAK

CacheDB's own export writes the same layout. Found/DNF status and date,
user flags, notes, corrected coordinates and user waypoints made on the
phone are in its `sqlite.db3`, so OpenSAK's GSAK import can read them
back. Logs written in CacheDB are not in the database but in CacheDB's
field-log file.

## Changes

- 0.1 (beta) — first version, for OpenSAK 1.24 (macro API 6)
