# Project Plan: Which Storms Hurt America the Most?

**Topic:** 30 years of U.S. storms (1996-2025): which kinds of storms kill, injure and destroy
the most, where and when they hit, whether they are getting worse, and which become federal
disasters. Forecasters' written storm reports add what the numbers leave out.

**Why we changed topic:** another group uses the BTS flight data. The flight version is saved
under the git tag `flight-version`.

## Research questions

1. **What and where:** Which storm types cause the most deaths, injuries and damage, and in which states, seasons and hours?
2. **Over time:** Have storms become more frequent or more damaging from 1996 to 2025?
3. **From storm to disaster:** Which storms lead to a FEMA disaster declaration? How do declared and undeclared storms differ in deaths and damage, and does that differ by region?
4. **Text:** What do the narratives tell us that the columns do not, e.g. how people died (in vehicles, in mobile homes), what was damaged, and which words mark the deadliest events?

## Data

| Folder | Dataset | Source | Size | Role |
|---|---|---|---|---|
| `data/raw/storms/` | Storm events, 1996-2025 | NOAA NCEI Storm Events Database | 1,780,730 rows, 51 columns | Primary (with free text) |
| `data/raw/fema/` | Disaster declarations, 1953-today | FEMA OpenFEMA | 70,596 rows | Secondary: government response |
| `data/raw/census/`, `data/states.csv` | State population 2020-2025 | Census Bureau | 52 rows | Secondary: per-person rates, regions |
| `data/raw/cpi/`, `data/cpi.csv` | Consumer price index 1996-2025 | Bureau of Labor Statistics | 30 rows | Helper: damage in 2025 dollars |

Free text is in the primary dataset: event narratives (1.09M) and episode narratives (275k).

## Steps

| Step | What | Script | Status |
|---|---|---|---|
| 1 | Questions and roles | — | Done |
| 2 | Download data | `R/01_download.R` | Done |
| 3 | Build DuckDB database (clean types, keep all rows, keep useful columns) | `R/02_build_db.R` | Done |
| 4 | Exploration: summary tables and first charts (`output/eda/`) | `R/03_eda.R` | Done |
| 5a | Q1 what and where (by type, state, month, hour) | `R/04_what_where.R` | Done (`output/q1/`) |
| 5b | Q2 over time (trends; inflation adjustment) | `R/05_trends.R` | Done (`output/q2/`) |
| 5c | Q3 storm to disaster (join storms + fema on county and dates) | `R/06_fema.R` | Done (`output/q3/`) |
| 5d | Q4 text mining (word counts, words by event type, deadly vs. not) | `R/07_text.R` | Done (`output/q4/`) |
| 6 | Killer Plot (grid only) | `R/08_killer_plot.R`, `R/killer_plot_functions.R` | Done (`output/killer_plot/`) |
| 7 | Shiny app showing the Killer Plot | `shiny/app.R` | Done |
| 8 | Report (Quarto PDF, 12-15 pages) | `report/report.qmd` | **Next** |
| 9 | Reveal.js slides + rehearsal (teammates) | `slides/` | |

**Killer Plot:** a U.S. tile map drawn with `grid` only, one square per state (plus DC and Puerto
Rico). Each square's fill is the harm per resident per year (five shades of blue), the line inside
is the yearly total 1996-2025, and the word at the bottom is the storm group that did the most harm
there. `killer_plot(data, states, group, measure)` draws it for any storm group and measure
(deaths, injuries, damage); the Shiny app calls the same function. The data it needs is in
`data/killer_plot_data.csv` (made by `R/08_killer_plot.R`), so the app runs without the database.

## Known limits and where they are handled

| Limit | Step 3 (database) | Step 5 (analysis) | Step 7 (report) |
|---|---|---|---|
| **Damage not adjusted for inflation** | Keep NOAA's dollars as recorded | 5b: convert to 2025 dollars with the BLS consumer price index (small extra table) | State which dollars are used |
| **Reporting changed over time** (more spotters, better radar, F to EF scale in 2007) | Keep the scale as recorded | 5b: compare deaths and big-damage events, which are less affected than small hail or wind reports | One paragraph in Limitations |
| **Zones are not counties** (41% of events) | `county_fips` only for county events | 5c: link zone events to FEMA by state; report the share linked by county | One sentence in Limitations |
| **Damage often missing** | Missing stays missing, not 0 | Say how many events have damage in each chart | One sentence in Limitations |
| **Not every event has a narrative** (61%) | Keep missing as missing | 5d: compare events with and without text | One sentence in Limitations |

## Rules we follow

- `data/raw/` is never edited. All cleaning is done by scripts.
- The database keeps **all rows**; each analysis filters for its own question.
- Charts and tables use plain-English labels, never raw column names.
- Killer Plot uses only `grid` primitives.
