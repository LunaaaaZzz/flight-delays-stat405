# Why Are Some Flights Always Delayed?

STAT 405/605 Final Project, Fall 2026

**Group members:** Eric Wang, Sandy Wang, Luna Zhou, Samantha Zhang

## Project

We study why U.S. flights were delayed in 2025: which airlines, airports and times are worst,
how much weather makes delays worse, and how one late flight passes its delay on to the same
plane's later flights. NASA safety reports written by pilots and controllers add the human side.

### Research questions

1. **Who and when:** Which airlines, airports and times of day have the most delays, and what causes do airlines report?
2. **Weather:** How much worse are delays on days with rain, snow, strong wind or thunderstorms?
3. **Domino effect:** When a plane arrives late, how much of that delay carries into its next flight?
4. **Text:** What themes appear in safety reports, and how do they relate to weather and delay patterns?

See [PROJECT_PLAN.md](PROJECT_PLAN.md) for the full plan and progress.

## Data

All data were downloaded on **October 23, 2026**.

### 1. Flights (primary dataset)

- **Source:** U.S. Department of Transportation, Bureau of Transportation Statistics (BTS),
  Airline On-Time Performance data
- **Website:** https://transtats.bts.gov/DL_SelectFields.aspx?QO_fu146_anzr=&gnoyr_VQ=FGJ
- **Files used:** the prezipped monthly files, one per month of 2025:
  `https://transtats.bts.gov/PREZIP/On_Time_Reporting_Carrier_On_Time_Performance_1987_present_2025_<month>.zip`
- **One row:** one scheduled domestic flight
- **Size:** 7,001,619 flights, 110 columns (we keep about 32)
- **Saved as:** `data/raw/bts/2025_01.zip` ... `2025_12.zip` (not on GitHub, about 350 MB)

| Month | Flights | Month | Flights |
|---|---|---|---|
| Jan | 539,747 | Jul | 631,428 |
| Feb | 504,884 | Aug | 602,378 |
| Mar | 600,872 | Sep | 562,439 |
| Apr | 583,950 | Oct | 605,844 |
| May | 605,648 | Nov | 570,550 |
| Jun | 611,575 | Dec | 582,304 |

### 2. Weather (secondary dataset: weather)

- **Source:** NOAA National Centers for Environmental Information (NCEI),
  Global Historical Climatology Network - Daily (GHCN-Daily)
- **Website:** https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily
- **Downloaded through:** NCEI Access Data Service, `dataset=daily-summaries`, 2025-01-01 to 2025-12-31
- **Coverage:** the 30 busiest origin airports in the 2025 flight data (65% of all flights),
  each matched to the NOAA station at that airport
- **One row:** one airport station, one day
- **Variables:** precipitation, snowfall, snow depth, average wind, fastest 2-minute and 5-second wind,
  maximum and minimum temperature, and flags for fog, thunder, ice pellets/sleet, and haze/smoke
- **Saved as:**
  - `data/raw/weather/ghcnd_daily_2025.csv` (daily weather)
  - `data/raw/weather/airport_station.csv` (airport code to NOAA station ID)

### 3. Safety reports (secondary dataset: free text)

- **Source:** NASA Aviation Safety Reporting System (ASRS)
- **Website:** https://asrs.arc.nasa.gov/search/database.html
- **Search used:** Date of Incident between January 2025 and December 2025,
  and Federal Aviation Regulations (FAR) Part = Part 121 (scheduled airlines)
- **One row:** one voluntary safety report by a pilot, controller, flight attendant or mechanic
- **Size:** 3,370 reports; every report has a written narrative (median about 180 words)
- **Saved as:**
  - `data/raw/text/asrs_2025_part121.csv` (the reports; the file has two header rows)
  - `data/raw/text/asrs_search_criteria.txt` (the exact search used)
- **Known limits:** NASA hides most airport names ("ZZZ") and the coded weather field is mostly empty.
  See PROJECT_PLAN.md for how we handle both.

### 4. Lookup tables (pending)

Airline and airport name tables from BTS. The BTS download form was down on October 23, 2026;
these will be added to `data/raw/lookups/` when it is back.

## Folder structure

```
flight_delays/
  data/
    raw/              original downloads, never edited
      bts/            flights (not on GitHub)
      weather/        NOAA weather
      text/           NASA ASRS reports
      lookups/        airline and airport names
    project.duckdb    database built by the scripts (not on GitHub)
  R/                  scripts, run in numbered order
  report/             Quarto report (PDF)
  PROJECT_PLAN.md     plan, decisions and progress
  README.md           this file
```

## How to set up the project

1. Install R, RStudio, and the packages `DBI` and `duckdb`.
2. Clone this repository and open the `flight_delays` folder in RStudio.
3. Run `R/01_download.R`. It downloads the 12 flight files (about 350 MB) into `data/raw/bts/`.
   The weather and text files are small and are already in the repository.
4. Run `R/02_build_db.R` to build `data/project.duckdb` (about 2-3 minutes, about 575 MB).
   It creates three tables: `flights` (7,001,619 rows), `weather` (10,948) and `asrs` (3,370).

## Rules

- Files in `data/raw/` are never edited by hand. All cleaning is done by scripts.
- The database keeps every row; each analysis filters for its own question.
- Charts and tables use plain-English labels, never raw column names.
- The Killer Plot uses only `grid` primitives.
