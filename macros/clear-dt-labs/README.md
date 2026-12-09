# clear-dt-labs

Lab Caches imported from Lab2Gpx have a Difficulty/Terrain rating of 1/1, even though Lab Caches
do not have a D/T rating. The consequence is that the D/T grid of finds for each of the 81 combinations 
gets biased towards 1/1.

Some GSAK users remove this D/T rating for Lab Caches using the Database->Global Replace function and
enabling the "With is raw SQL" option. This allows values outside the normal 1-5 range to be assigned. 

This macro provides the same function for OpenSAK. It removes the D/T rating of all Lab caches within the 
current filter.

Note that if lab caches are re-imported from Lab2Gpx after running this macro, then the D/T ratings will
be restored to 1/1 and this macro will need running again.

## What it needs

- OpenSAK with macro API version 3 or newer
- Permissions: write

## How to use it

1. In OpenSAK select a database within which Difficulty/Terrain ratings of Lab Caches are to be
   cleared.
2. Set a filter if only certain caches are to be updated
3. Run the macro from **Macros → Macro manager…**.
4. Alternatively for 1-3, it can be run headless from command line when it will update all Lab
   caches in the specified database

## Changes

- 1.2 — add headless item to header
- 1.1 — minor changes following review
- 1.0 — first version
