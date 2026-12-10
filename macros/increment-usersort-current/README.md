# Increment User_sort (current cache)

Gives the selected cache the next free number in the `user_sort` field: it
finds the highest `user_sort` in the whole database and writes that
number plus `INCREMENT` to the selected cache. Handy for numbering caches in the
order you want to visit them, one click per cache.

## What it needs

- OpenSAK 1.22.0 or newer (macro API version 3 or newer)
- Permissions: `write` — the macro changes the `user_sort` field of the
  selected cache.

## How to use it

1. Select a cache in the list.
2. Run the macro from **Macros → Macro manager…**.
3. A message shows the cache code and its new `user_sort` number.

All caches of the active database are looked at when finding the highest
number, whatever the current filter shows. Caches with an empty `user_sort`
are ignored; if none has a number yet, the selected cache gets `1`.

To count up in steps other than 1, change `INCREMENT` at the top of the
`.lua` file.

## Changes

- 0.1 — first version
