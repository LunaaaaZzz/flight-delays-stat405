# Project Plan: Why Are Some Flights Always Delayed?

**Topic:** Why U.S. flights get delayed in 2025: which airlines, airports and times are worst,
how much weather makes it worse, and how one late flight passes its delay on to the same
plane's later flights. NASA pilot and controller safety reports add the human side.

## Research questions

1. **Who and when:** Which airlines, airports and times of day have the most delays, and what causes do airlines report?
2. **Weather:** How much worse are delays on days with rain, snow, strong wind or thunderstorms?
3. **Domino effect:** When a plane arrives late, how much of that delay carries into its next flight? Does delay build up over the day?
4. **Text:** What themes appear in safety reports, and how do they relate to weather and the delay patterns?

## Data

| Folder | Dataset | Source | Size | Role |
|---|---|---|---|---|
| `data/raw/bts/` | Flights, 2025 | U.S. DOT, Bureau of Transportation Statistics (prezipped On-Time files) | 7,001,619 rows | Primary |
| `data/raw/weather/` | Daily weather, top 30 airports, 2025 | NOAA NCEI GHCN-Daily | ~11,000 rows | Secondary: weather |
| `data/raw/text/` | Safety reports, Part 121, 2025 | NASA ASRS Database Online | 3,370 reports | Secondary: free text |
| `data/raw/lookups/` | Airline and airport names | BTS lookup tables | small | Helper (pending: BTS site down) |

## Steps

| Step | What | Script | Status |
|---|---|---|---|
| 1 | Questions and roles | — | Done |
| 2 | Download data | `R/01_download.R` | Done (lookups pending) |
| 3 | Build DuckDB database (clean types, keep all rows, keep useful columns) | `R/02_build_db.R` | Done |
| 4 | Exploration: summary tables and first charts | `R/03_eda.R` | **Next** |
| 5a | Q1 who and when | `R/04_who_when.R` | |
| 5b | Q2 weather (join flights + weather on airport and date) | `R/05_weather.R` | |
| 5c | Q3 domino effect (LAG over tail number) | `R/06_domino.R` | |
| 5d | Q4 text mining (**both ASRS limits handled here**) | `R/07_text.R` | |
| 6 | Killer Plot (grid only) | `R/08_killer_plot.R` | concept from week 2 |
| 7 | Report (Quarto PDF, 12-15 pages) | `report/report.qmd` | |
| 8 | Shiny app + Reveal.js slides + rehearsal | `shiny/`, `slides/` | |

## The two ASRS limits: where each is handled

| Limit | Step 3 (database) | Step 5d (text analysis) | Step 7 (report) |
|---|---|---|---|
| **1. Most airports hidden** ("ZZZ"; 436 reports at top-30 airports) | Extract airport code; `ZZZ` becomes NULL; month becomes a real date | Link **all** reports by **month**; link by **airport** only for hubs with >= 20 reports (ORD, SFO, EWR, IAH, CLT, DEN) | One sentence in Limitations |
| **2. Weather field mostly empty** (298 of 3,370 filled) | Keep NASA's weather field as is | Build our own weather flags from narrative keywords (915 reports mention weather); validate against NASA's 298 labels (currently 68% agreement, improve the word list); compare monthly weather-report share with NOAA bad-weather days and BTS weather delays | Report agreement rate; present as a finding (text holds 3x more weather information than the coded field) |

## Rules we follow

- `data/raw/` is never edited. All cleaning is done by scripts.
- The database keeps **all rows**; each analysis filters for its own question.
- Charts and tables use plain-English labels, never raw column names.
- Killer Plot uses only `grid` primitives.
