# Combined statistics

Writes one web page with statistics, maps and banners of the caches you found
and of the caches you own, and opens it in your browser.

Please see this macro as a proof of concept. It is not polished and may contain
bugs. And most of all see it as a starting point for your own statistics page,
which you can adapt to your needs.

## Requirements

- OpenSAK 1.22.0 or newer (macro API 4).
- The macro has the permission `open`, which it needs to show the page in your
  browser. It does not change any cache data.
- Your finds and your own caches in OpenSAK. The macro expects them in two
  databases called `Found` and `Placed`; you can change this in the settings.

## Installation

1. Copy `combined_statistics.lua` into OpenSAK's macros folder.
2. Open the macro in an editor and adapt the settings at the top to your own
   data (see [Settings](#settings)). At least check the database names, the
   user data fields, `COUNTY_COUNTRY` and `OWNED_COUNTY`.

## Usage

Start the macro from OpenSAK's macro list. It asks nothing: it reads the
databases, writes the page and opens it in your browser.

The page has two groups of tabs:

| Tab | Found | Owned |
| --- | --- | --- |
| **Statistics** | Finds per year, total finds, finds by placed and found date, age of the caches, weekdays, distance and direction from home, sizes, types, difficulty/terrain, elevation, records and milestones | Finds received per year, month and weekday, caching karma, caches placed per year, types, sizes, difficulty/terrain, hide dates, logs received, records, finds and favourites per cache, top finders |
| **Maps** | Your finds as dots; countries, states and counties coloured by number of finds | Your caches as dots, and those in one county of your choice |
| **Banners** | The banner images of the caches you found | The banner images of your own caches |

*Caching karma* is the number of finds your caches received for each find of
your own.

The page is saved as `combined_statistics.html` in OpenSAK's temp folder. Every
run replaces it, so copy the file if you want to keep it. If one of the two
databases has nothing to report, its tabs show a short note instead. If neither
has, no page is written and the macro log tells you why.

### Settings

The settings are at the top of the macro, under "Settings you can change".
`nil` means "not set".

**Fields you fill in yourself.** These are optional. If you use the user data
fields for something else, set them to `nil` or to the number of another field.

| Setting | Value in the macro | What it does |
| --- | --- | --- |
| `HOME_FIELD` | `2` | User data field (1 to 4) with the name of the user location that was your home at the time of a find. It is used for the distance and the direction from home. Useful if you have moved. |
| `SKIP_FIELD` | `3` | User data field where an `X` leaves a find out of the distance travelled and of the records for most countries, states and counties in a day. |
| `PLACED_DATE_FIELD` | `4` | User data field with the date a cache was placed (`YYYY-MM-DD`). It is used instead of the hidden date for the age of a cache when you found it. |
| `BANNER_FIELD` | `"BannerUrl"` | Custom field with the web address of a banner image. |

#### Finds

| Setting | Value in the macro | What it does |
| --- | --- | --- |
| `FOUND_DATABASE` | `'Found'` | Database with your finds; `nil` = the active database. |
| `FOUND_SORTFIELD` | `"user_sort"` | Field that holds the order of your finds. It decides the milestones and the distance travelled. `nil` = by found date, then by the order of the logs. |
| `HOME` | `nil` | Your home coordinates, e.g. `{ lat = 47.3769, lon = 8.5417 }`; `nil` = the active centre point. See the note on home below. |
| `COUNTRY` | `nil` | Country whose states are counted; `nil` = the country with the most finds. |
| `COUNTY_COUNTRY` | `"Germany"` | Country of the county map, written as in your cache data. |
| `MILESTONE_STEP` | `nil` | List every so many finds as a milestone, e.g. `500`; `nil` = 100, 500 or 1000, depending on your number of finds. |
| `MAIN_TYPES` | `4` | Number of cache types shown on their own in "Finds per year"; the rest is shown as "Other". |
| `ELEVATION_FINDS` | `5` | Number of highest and of lowest finds listed. |

#### Owned caches

| Setting | Value in the macro | What it does |
| --- | --- | --- |
| `PLACED_DATABASE` | `'Placed'` | Database with your own caches; `nil` = the active database. |
| `OWNER` | `nil` | Owner name whose caches are shown, e.g. `"MyTeamName"`; `nil` = your account in OpenSAK's Settings. |
| `OWNED_COUNTY` | `"Hochtaunuskreis"` | County that gets its own map of your caches. |
| `MIN_FINDS` | `10` | Finds a cache needs to count for "Most favourites per find". |
| `TOP_FINDERS` | `20` | Number of geocachers listed under "Top finders". |
| `OWNED_COLOR`, `OWNED_COLOR_DARK` | `"#1e8449"`, `"#3fae6c"` | Colour of the owned part, and the one for its links, charts and maps when your browser uses the dark theme. |

#### Page

| Setting | Value in the macro | What it does |
| --- | --- | --- |
| `FILE` | `combined_statistics.html` in the temp folder | Where the page is saved. |
| `OPEN` | `true` | `false` = write the page without opening it. |
| `TIMESTAMPS` | `false` | `true` = after each statistic, write the time, the seconds since the previous line (CPU time, approximate) and the name of the statistic to the macro log. Useful to find out what makes the macro slow. |

## Examples

- **Finds and own caches in one database:** set `FOUND_DATABASE = nil` and
  `PLACED_DATABASE = nil`, make that database the active one and run the macro.
- **No find numbers in `user_sort`:** set `FOUND_SORTFIELD = nil`. Your finds
  are then ordered by found date, and finds of the same day by the order of
  their logs.
- **Have a look into the examples folder:** Here you find an example of a fictual
  geocacher 'DemoCacher' with a lot of fictual data, fictual statistics and why they
  are as they are...

## Notes

- **Not for your geocaching.com profile.** The profile editor removes the
  charts, maps and styles.
- **Maps** need OpenSAK's boundary data, the one used by *Update location*.
  Without it you see a short note instead of the map. County outlines are
  downloaded per country the first time they are needed.
- **Missing countries or states:** names that OpenSAK does not recognise, e.g.
  because of another spelling, are listed at the end of the Maps tab of your
  finds. They are not counted in the tiles and maps.
- **Banners** are loaded from the internet when you look at the page.
- **Finds without a found date** are not counted.
- **Home:** distances and directions are measured from the location named in
  `HOME_FIELD`, else from "★ Home" in your user locations, else from `HOME` or
  the active centre point. A find made from another home therefore counts in the
  direction it lies from that home.
- **Finds received** per month, top finders and the log records are only
  complete if you imported all logs of your caches.
- **Lifetime of archived caches** ends at their latest log, because OpenSAK does
  not store when a cache was archived. Events have no lifetime.

## Changes

- 0.13 - initial version
