# DemoCacher

DemoCacher is the made-up geocacher whose data the macro
[combined_statistics.lua](../combined_statistics.lua) was written for. Some of
the macro's settings only make sense once you know how DemoCacher keeps their
data. This page describes those habits, so that you can see which settings you
need to change for your own data.

DemoCacher is also the default user name of the tool [demo-db.py](../../demo-db/demo-db.lua). That tool makes the caches, finds and owned caches, but not the habits below.

## Two databases

DemoCacher keeps finds and own caches apart: the caches they found are in a
database called `Found`, and the caches they hide are in a database called
`Placed`. So the macro reads each part from its own database
(`FOUND_DATABASE`, `PLACED_DATABASE`). Only *Caching karma* uses both, because
it compares the finds received with DemoCacher's own finds.

In the `Found` database Democacher keeps only own logs and the log for publishing
the listing, whereas in the `Placed` database they keep them all.

If you keep everything in one database, set both settings to `nil` and make
that database the active one.

## Numbered finds

Every find has a number in `user_sort`: 1 for the first find, 2 for the
second, and so on. DemoCacher numbers the finds in the order they were made,
also when several were made on the same day. Macros such as
[increment-usersort-current.lua](../../increment-usersort-current/increment-usersort-current.lua) and
[renumber-usersort.lua](../../renumber-usersort/renumber-usersort.lua) help with this.

This number decides the milestones (find 100, 500, …) and the order in which
the distance travelled is added up (`FOUND_SORTFIELD = "user_sort"`). If you
don't number your finds, set `FOUND_SORTFIELD = nil`: the finds are then
ordered by found date, and finds of the same day by the order of their logs.

## Several homes

DemoCacher has moved house. Each home is a user location in OpenSAK's
settings, and the current one is called "★ Home". User data 2 of each find
holds the name of the user location that was home when the cache was found
(`HOME_FIELD = 2`). So "Distance from home" and "Farthest from home" are
measured from the home of that time, not from today's home.

The direction from home follows the same idea (or `HOME`).

![Original](where_orig.png) ![Tweaked](where_tweaked.png)

## Finds marked with X

Few challenges DemoCacher writes a note without having met the criteria. The find
logs DemoCacher when they meet them and puts an `X` in
user data 3 of such finds (`SKIP_FIELD = 3`). They are left out of the
distance travelled and of the records for the most countries, states and
counties in a day. The next distance is measured from the last find without
an `X`.

![Original](travelled_orig.png) ![Tweaked](travelled_tweaked.png)

## The real date available

The hidden date of a listing is not always the day the cache was available for
a find. So DemoCacher puts the publish date in user data 4 as `YYYY-MM-DD` (`PLACED_DATE_FIELD = 4`). It is used for the age of a cache when it was found;
for all other finds the hidden date is used.

![Original](age_orig.png) ![Tweaked](age_tweaked.png)

## Banners

DemoCacher collects the banners of the caches they find and hide. The address
of each banner is in the custom field `BannerUrl` (`BANNER_FIELD`). It is
either the address alone or the `src="…"` part copied from the listing's
image tag. Each banner is shown once on the *Banners* tabs.

## Caching in Germany

Most of DemoCacher's finds are in Germany, so the states map shows the
country with the most finds, and the county map is set to Germany
(`COUNTY_COUNTRY = "Germany"`). Their own caches are mostly in the
Hochtaunuskreis, which gets its own map (`OWNED_COUNTY = "Hochtaunuskreis"`).

## As an owner

- DemoCacher hides traditional caches, events and Lab Caches. Events count
  for "events hosted" and "attendees", but not for lifetimes or "found most
  often". Lab Caches are left out of "Finds and favourites per cache".
- DemoCacher imports all logs of their own caches. Without them, finds
  received per month, the top finders and the log records would be
  incomplete.
- DemoCacher's geocaching.com name is entered in OpenSAK's settings, so
  OpenSAK marks their caches as theirs and `OWNER` can stay `nil`. A team or a
  second account would need `OWNER`.

## What else DemoCacher likes to see

- Streaks and breaks, finds per weekday and per day of the year.
- A full difficulty/terrain grid.
- Elevation of each find, filled in with
  [update-elevation-current.lua](../../update-elevation-current/update-elevation-current.lua), for the
  highest and lowest finds.
- Records such as the most cache types, countries, states or counties in one
  day, and the weekend with the most finds.

## How to recreate the stats

To get the same page as DemoCacher, OpenSAK needs these settings and data:

- **Your geocaching.com username** in OpenSAK's Settings. OpenSAK uses it to
  mark the caches you own. Without it, set `OWNER` in the macro.
- **Two databases**, `Found` and `Placed`, with these names. In `Placed`,
  import all logs of your caches.
- **User locations** in Settings: one called "★ Home" for your current home,
  and one for each earlier home. Name them exactly as they are written in
  user data 2 of your finds. Case, and spaces at either end, don't matter.
- **The active centre point** at your home. Directions are measured from it,
  and it is also used for distances when a find names no home and there is
  no "★ Home".
- **The custom field `BannerUrl`** in both databases, filled in for the
  caches that have a banner.
- **Boundary data**, the data that *Update location* uses. The maps need it.
  The county outlines for Germany are downloaded the first time the macro
  needs them.
- **Country, state and county** filled in for your caches, e.g. with *Update
  location*. The county map and the map of `OWNED_COUNTY` use the county.
- **Elevation** filled in for your finds, e.g. with
  [update-elevation-current.lua](../../update-elevation-current/update-elevation-current.lua). Finds without
  an elevation are left out of the elevation chart and table.
- **The permission `open`** for the macro, so that it can show the page in
  your browser.

## When you want to be Democacher

- **Your geocaching.com username** in OpenSAK's Settings is '**DemoCacher**'.
- **Two databases**, use two DBs for your finds and owned caches. I started with
  Demo-DB but did quite some changes to form them to my liking.
- **User locations** in Settings should be the different places you lived in.
- **The active centre point** is your current home.
- **The banner files** please excuse the simple flags I used.
- **A macro** can help to put DemoCacher's habits into your data [demo-habits.lua](demo-habits.lua)
