# Renumber User_sort

Gives a set of caches new, gap-free `user_sort` numbers (1, 2, 3, …) in the
order you choose. Handy to repair a "find number" sequence with gaps or
duplicates, or to number caches in the order they are shown in the list.

## What it needs

- OpenSAK 1.22.0 or newer (macro API version 3 or newer)
- Permissions: `write` — the macro changes the `user_sort` field of the
  caches it renumbers. On the first run OpenSAK asks whether the macro may
  change the database.

## Installation

Copy `renumber-usersort.lua` into OpenSAK's macros folder.

## How to use it

1. **Make a backup of the database first** — there is no undo.
2. Run the macro from **Macros → Macro manager…**.
3. Choose in the form:

   | Field | Option | What it does |
   |---|---|---|
   | **Which caches** | *Caches of the active filter* | Only what the list shows now. |
   | | *All caches of the database* | Every cache, whatever the filter shows. |
   | | *Only caches that already have a user_sort* | Every cache with a number; caches without one stay empty. |
   | **Order** | *Current user_sort* | Keeps the existing order and closes gaps and duplicates (1, 2, 5, 5, 9 → 1, 2, 3, 4, 5). Caches without a number come last. |
   | | *Order of the list (grid)* | The order the list is sorted in now. Only possible together with *Caches of the active filter*. |
   | | *Find date, oldest first* | Caches without a find date come last. |
   | **Start at** | a whole number from 1 to 100000 | The number of the first cache. |
   | **Step** | a whole number from 1 to 100 | The gap between two numbers: e.g. 1 and 1 gives 1, 2, 3, …; 10 and 10 gives 10, 20, 30, … |

4. Click OK. The macro asks whether to renumber the caches, e.g.
   "Renumber 12 of 250 caches (1–250)?". Click **Yes** to write the numbers;
   the macro then tells you how many caches changed. **No** stops without
   changing anything. Caches that already had the right number are not
   touched; if all of them already had it, the macro says so and asks
   nothing.

The form remembers your choices for the next run. Ties (same `user_sort` or
same find date) are ordered by cache code, so running the macro twice gives
the same result.

## Examples

- **Repair a find-number sequence:** *Only caches that already have a
  user_sort*, *Current user_sort*, Start at 1, Step 1. The numbers become
  1, 2, 3, … in their old order, without gaps or duplicates.
- **Number the caches of a filter as listed:** set the filter and sort the
  list as you want, then choose *Caches of the active filter*, *Order of the
  list (grid)*, Start at 1, Step 1.

## Notes

- **Make a backup of the database first** — there is no undo.
- *Order of the list (grid)* works only with *Caches of the active filter*.
- **Caches outside the chosen set keep their `user_sort`.** If you renumber
  only the caches of the active filter, their new numbers can clash with
  numbers of caches the filter hides.
- Only caches whose number changes are written.

## Changes

- 0.1 — first version