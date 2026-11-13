# Which Storms Hurt America the Most?

STAT 405/605 Final Project, Fall 2026

**Group members:** Eric Wang, Sandy Wang, Luna Zhou, Samantha Zhang

## Project

We study 30 years of U.S. storms (1996-2025): which kinds of storms kill, injure and destroy
the most, where and when they hit, whether they are getting worse, and which of them become
federal disasters. The forecasters' written storm reports add what the numbers leave out.

### Research questions

1. **What and where:** Which storm types cause the most deaths, injuries and damage, and in which states, seasons and hours?
2. **Over time:** Have storms become more frequent or more damaging from 1996 to 2025?
3. **From storm to disaster:** Which storms lead to a federal (FEMA) disaster declaration, and how do declared and undeclared storms differ?
4. **Text:** What do the written storm reports tell us, e.g. how people died or what was damaged, that the coded columns do not?

See [PROJECT_PLAN.md](PROJECT_PLAN.md) for the full plan and progress.

> This repository started as a flight-delay project. That version is saved under the git tag
> `flight-version` (`git checkout flight-version` to see it).

## Data

All data were downloaded on **October 28, 2026**.

### 1. Storm events (primary dataset)

- **Source:** NOAA National Centers for Environmental Information (NCEI), Storm Events Database
- **Website:** https://www.ncei.noaa.gov/stormevents/
- **Files used:** the yearly "details" files, 1996-2025, from
  https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/
  (`StormEvents_details-ftp_v1.0_d<year>_c<date NOAA re-created the file>.csv.gz`)
- **One row:** one storm event: one type of weather (tornado, flash flood, hail, ...) in one county
  or forecast zone, written up by a National Weather Service office
- **Size:** 1,780,730 events, 51 columns (we keep 37)
- **Free text:** every event can carry an *event narrative* (what happened at that place), and
  every episode (the whole storm system) an *episode narrative*
- **Why 1996:** before 1996 NOAA recorded only tornadoes, hail and thunderstorm wind, without narratives
- **Saved as:** `data/raw/storms/` (30 files, about 290 MB, not on GitHub)

### 2. Disaster declarations (secondary dataset)

- **Source:** Federal Emergency Management Agency (FEMA), OpenFEMA, Disaster Declarations Summaries (v2)
- **Website:** https://www.fema.gov/openfema-data-page/disaster-declarations-summaries-v2
- **File used:** https://www.fema.gov/api/open/v2/DisasterDeclarationsSummaries.csv
- **One row:** one county (or tribal area) included in a federal disaster or emergency declaration
- **Size:** 70,596 rows, 1953 to today
- **What it adds:** the government's response. A storm event can be linked to a declaration for
  the same county and dates.
- **Saved as:** `data/raw/fema/DisasterDeclarationsSummaries.csv` (about 24 MB, not on GitHub)

### 3. State population (secondary dataset)

- **Source:** U.S. Census Bureau, Population Estimates Program, Vintage 2025 state totals
- **Website:** https://www.census.gov/programs-surveys/popest.html
- **File used:** https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/state/totals/NST-EST2025-ALLDATA.csv
- **What it adds:** population, region and division, e.g. for storm deaths per million people
- **Saved as:**
  - `data/raw/census/NST-EST2025-ALLDATA.csv` (the original file)
  - `data/states.csv` (made by `R/01_download.R`): one row per state (50 states, DC, Puerto Rico),
    with `state_fips`, `state`, `state_name`, `region`, `division`, `pop_2020` ... `pop_2025`
- **Joins on:** `state_fips`. NOAA uses its own codes for lakes, seas and territories (81-99;
  Puerto Rico is 99 in NOAA but 72 in the Census), so those storm rows find no state.

### 4. Consumer price index (helper table)

- **Source:** U.S. Bureau of Labor Statistics, CPI for All Urban Consumers (CPI-U), U.S. city
  average, all items, series `CUUR0000SA0`, yearly average
- **Website:** https://www.bls.gov/cpi/
- **Files used:** the BLS public API, https://api.bls.gov/publicAPI/v2/timeseries/data/CUUR0000SA0
  (three requests of 10 years each)
- **What it adds:** converts storm damage to 2025 dollars ($1 in 1996 = $2.05 in 2025)
- **Saved as:** `data/raw/cpi/` (the three API answers) and `data/cpi.csv` (`year`, `cpi`),
  made by `R/01_download.R`

## Folder structure

```
flight_delays/
  data/
    raw/              original downloads, never edited (not on GitHub)
      storms/         NOAA storm events, one file per year
      fema/           FEMA disaster declarations
      census/         Census state population
    states.csv        one row per state, made from the Census file
    cpi.csv           consumer price index per year, made from the BLS files
    project.duckdb    database built by the scripts (not on GitHub)
  R/                  scripts, run in numbered order
  report/             Quarto report (PDF)
  PROJECT_PLAN.md     plan, decisions and progress
  README.md           this file
```

## How to set up the project

1. Install R, RStudio, and the packages `DBI`, `duckdb`, `ggplot2`, `scales` and `shiny`.
2. Clone this repository. In RStudio: **File > New Project > Version Control > Git**, and paste
   `https://github.com/LunaaaaZzz/flight-delays-stat405.git`.
3. Make sure R's working folder is the project folder (the one that contains `data/` and `R/`).
   Opening the project in RStudio does this; otherwise use `setwd("path/to/the/folder")`.
4. Run `R/01_download.R`. It downloads the 30 storm files and the FEMA file (about 315 MB,
   1-2 minutes).
5. Run `R/02_build_db.R`. It builds `data/project.duckdb` (about 1 minute, about 480 MB).

When `02_build_db.R` finishes, it prints these row counts. If yours match, your database is the
same as everyone else's:

| Table | Rows |
|---|---|
| `storms` | 1,780,730 |
| `episodes` | 394,383 |
| `fema` | 70,596 |
| `states` | 52 |
| `event_groups` | 56 |
| `cpi` | 30 |

NOAA and FEMA update their files from time to time, so a later download may differ slightly.

## The database

`data/project.duckdb` is a DuckDB database: one file that holds all the data as tables,
which we query with SQL from R.

```r
library(DBI)
con <- dbConnect(duckdb::duckdb(), dbdir = "data/project.duckdb", read_only = TRUE)
dbGetQuery(con, "SELECT event_type, sum(deaths_direct) AS deaths FROM storms
                 GROUP BY 1 ORDER BY 2 DESC LIMIT 10")
dbDisconnect(con, shutdown = TRUE)
```

### Tables

| Table | One row is | Key | Main columns |
|---|---|---|---|
| `storms` | one storm event | `event_id` | `episode_id`, `event_type`, `begin_date`, `begin_hour`, `year`, `month`, `state`, `county_fips`, `injuries_direct`, `deaths_direct`, `damage_property_usd`, `damage_crops_usd`, `magnitude`, `tor_f_scale`, `begin_lat`, `begin_lon`, `event_narrative` |
| `episodes` | one storm system | `episode_id` | `episode_narrative` |
| `fema` | one county in one declaration | `id` | `disaster_number`, `declaration_type`, `incident_type`, `title`, `incident_begin`, `incident_end`, `state_fips`, `county_fips` |
| `states` | one state (50 states, DC, Puerto Rico) | `state_fips` | `state`, `state_name`, `region`, `division`, `pop_2020` ... `pop_2025` |
| `event_groups` | one NOAA event type | `event_type` | `event_group`: one of 10 groups (Heat, Flood, Tornado, Thunderstorm, Hurricane & tropical, Winter & cold, Wind, Coast & sea, Fire & drought, Other) |
| `cpi` | one year, 1996-2025 | `year` | `cpi` (index), `to_2025` (multiply that year's dollars by this to get 2025 dollars) |

The database also has three views for the flipped class problems: `main_data` (= `storms`),
`second_data` (= `states`) and `clean_data` (the main storm columns, plus `damage_band` and
`join_key`, the cleaned state name).

Column descriptions are in the comments of `R/02_build_db.R`.

### How the tables link

- `storms` to `episodes`: `storms.episode_id = episodes.episode_id`
- `storms` to `fema`: same county and the storm began during the incident:
  `storms.county_fips = fema.county_fips AND storms.begin_date BETWEEN fema.incident_begin AND fema.incident_end`.
  Storms recorded by forecast zone have no county, so they link by state only (`state_fips`).
- `storms` to `states`: by name, `lower(storms.state) = lower(states.state_name)` (or
  `clean_data.join_key`). Not by code: Puerto Rico is 99 in NOAA but 72 in the Census.
  52,423 events (lakes, coastal waters, other territories) have no state.

### Things to know

- **Every row is kept.** Filter in each query, e.g. `WHERE year >= 2000` or `WHERE deaths_direct > 0`.
- **Damage is in dollars of its own year**, not adjusted for inflation. For 2025 dollars, join
  `cpi USING (year)` and multiply by `to_2025`. Missing damage means "not reported", which is
  not the same as 0. NOAA fills in damage for the latest storms late, so 2024-2025 damage is too low.
- **Counties vs. zones:** 59% of events are recorded by county (`cz_type = 'C'`), the rest by
  National Weather Service forecast zone (`'Z'`) or marine zone (`'M'`). Only county events
  have a `county_fips`.
- **Tornado scale** changed from Fujita (`F0`-`F5`) to Enhanced Fujita (`EF0`-`EF5`) in 2007.
- Times are local, text in `hhmm` form (`'0659'`); use `begin_hour` for the hour.
- 61% of events have an event narrative and 70% of episodes have an episode narrative.
- Three events have no episode.
- NOAA's older files contain stray quotes, so they are read with lenient CSV parsing. The row
  counts match the raw files exactly.

## Rules

- Files in `data/raw/` are never edited by hand. All cleaning is done by scripts.
- The database keeps every row; each analysis filters for its own question.
- Charts and tables use plain-English labels, never raw column names.
- The Killer Plot uses only `grid` primitives.
