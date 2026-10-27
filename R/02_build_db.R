# =============================================================================
# 02_build_db.R - Build the DuckDB database from the raw files
# =============================================================================
#
# Run from the project folder (flight_delays/), after R/01_download.R.
# Creates data/project.duckdb with three tables:
#
#   flights   one row per scheduled flight, 2025 (BTS)          ~7.0M rows
#   weather   one row per airport per day, 30 airports (NOAA)   ~11,000 rows
#   asrs      one row per safety report, 2025, Part 121 (NASA)  3,370 rows
#
# Rules (see PROJECT_PLAN.md):
#   - keep only useful columns, give them clear names and proper types
#   - keep EVERY row: analyses filter for their own questions
#   - never edit the files in data/raw/
#
# The database is rebuilt from scratch each time. Takes a few minutes.
# Packages: DBI, duckdb
# =============================================================================

library(DBI)

db_file <- "data/project.duckdb"

if (!dir.exists("data/raw")) {
  stop("Run this script from the project folder (flight_delays/). ",
       "Current folder: ", getwd())
}

unlink(c(db_file, paste0(db_file, ".wal")))
con <- dbConnect(duckdb::duckdb(), dbdir = db_file)
run <- function(sql, ...) invisible(dbExecute(con, sql, ...))

# BTS writes every number with decimals ("-3.00") and every flag as "0.00"/"1.00".
# These helpers turn that text into integers and TRUE/FALSE.
run("CREATE MACRO to_int(x)  AS CAST(round(CAST(x AS DOUBLE)) AS INTEGER)")
run("CREATE MACRO to_bool(x) AS CAST(CAST(x AS DOUBLE) AS BOOLEAN)")
run("CREATE MACRO to_text(x) AS NULLIF(trim(x), '')")


# -----------------------------------------------------------------------------
# 1. flights
# -----------------------------------------------------------------------------
# Key: date + airline + flight number + origin. The same flight number can fly
# several legs a day (e.g. ORD -> DEN -> LAX), so origin is part of the key.

run("
CREATE TABLE flights (
  flight_date          DATE     NOT NULL,
  day_of_week          TINYINT,          -- 1 = Monday ... 7 = Sunday
  airline              VARCHAR  NOT NULL, -- two-letter code, e.g. AA, DL, WN
  flight_number        INTEGER  NOT NULL,
  tail_number          VARCHAR,          -- the physical plane, e.g. N104NN
  origin               VARCHAR  NOT NULL, -- airport code, e.g. ORD
  origin_city          VARCHAR,
  origin_state         VARCHAR,
  dest                 VARCHAR,
  dest_city            VARCHAR,
  dest_state           VARCHAR,
  sched_dep_time       VARCHAR,          -- 'hhmm' local time, text to keep the leading zero
  dep_time             VARCHAR,          -- actual; '2400' = midnight
  dep_hour             TINYINT,          -- hour of the scheduled departure, 0-23
  dep_time_block       VARCHAR,          -- e.g. '0600-0659'
  dep_delay            INTEGER,          -- minutes, negative = early
  dep_delayed_15       BOOLEAN,          -- departed 15+ minutes late
  taxi_out             INTEGER,          -- minutes
  sched_arr_time       VARCHAR,
  arr_time             VARCHAR,
  arr_delay            INTEGER,          -- minutes, negative = early
  arr_delayed_15       BOOLEAN,          -- arrived 15+ minutes late
  taxi_in              INTEGER,
  cancelled            BOOLEAN,
  cancellation_code    VARCHAR,          -- A carrier, B weather, C air traffic system, D security
  diverted             BOOLEAN,
  sched_elapsed_min    INTEGER,          -- scheduled gate-to-gate time
  actual_elapsed_min   INTEGER,
  distance_mi          INTEGER,
  -- delay causes, in minutes; filled in only when arr_delay >= 15
  carrier_delay        INTEGER,
  weather_delay        INTEGER,
  nas_delay            INTEGER,          -- National Airspace System (air traffic control, volume)
  security_delay       INTEGER,
  late_aircraft_delay  INTEGER,          -- the plane arrived late from its previous flight
  PRIMARY KEY (flight_date, airline, flight_number, origin)
)")

zips <- sort(list.files("data/raw/bts", pattern = "\\.zip$", full.names = TRUE))
if (length(zips) != 12) warning("Expected 12 flight files, found ", length(zips))

tmp <- file.path(tempdir(), "bts")
for (z in zips) {
  cat("Loading", basename(z), "... ")
  dir.create(tmp, showWarnings = FALSE)
  csv_name <- grep("\\.csv$", unzip(z, list = TRUE)$Name, value = TRUE)
  unzip(z, files = csv_name, exdir = tmp)
  csv <- normalizePath(file.path(tmp, csv_name), winslash = "/")

  n <- dbExecute(con, "
    INSERT INTO flights
    SELECT
      CAST(FlightDate AS DATE),
      CAST(DayOfWeek AS TINYINT),
      Reporting_Airline,
      to_int(Flight_Number_Reporting_Airline),
      to_text(Tail_Number),
      Origin, OriginCityName, OriginState,
      Dest, DestCityName, DestState,
      to_text(CRSDepTime),
      to_text(DepTime),
      CAST(substr(CRSDepTime, 1, 2) AS TINYINT) % 24,
      DepTimeBlk,
      to_int(DepDelay), to_bool(DepDel15), to_int(TaxiOut),
      to_text(CRSArrTime), to_text(ArrTime),
      to_int(ArrDelay), to_bool(ArrDel15), to_int(TaxiIn),
      to_bool(Cancelled), to_text(CancellationCode), to_bool(Diverted),
      to_int(CRSElapsedTime), to_int(ActualElapsedTime), to_int(Distance),
      to_int(CarrierDelay), to_int(WeatherDelay), to_int(NASDelay),
      to_int(SecurityDelay), to_int(LateAircraftDelay)
    FROM read_csv(?, all_varchar = true)",
    params = list(csv))
  cat(format(n, big.mark = ","), "rows\n")
  unlink(tmp, recursive = TRUE)
}


# -----------------------------------------------------------------------------
# 2. weather
# -----------------------------------------------------------------------------
# GHCN-Daily weather-type flags (WT..) are "1" when the event happened and
# blank otherwise, so blank means FALSE, not missing.

run("
CREATE TABLE weather (
  airport          VARCHAR NOT NULL,  -- matches flights.origin / flights.dest
  date             DATE    NOT NULL,  -- matches flights.flight_date
  station_id       VARCHAR,
  station_name     VARCHAR,
  precip_in        DOUBLE,            -- precipitation, inches
  snow_in          DOUBLE,            -- snowfall, inches
  snow_depth_in    DOUBLE,
  avg_wind_mph     DOUBLE,
  max_wind_2min_mph DOUBLE,           -- fastest 2-minute wind
  max_gust_mph     DOUBLE,            -- fastest 5-second wind
  temp_max_f       INTEGER,
  temp_min_f       INTEGER,
  fog              BOOLEAN,
  thunder          BOOLEAN,
  ice_pellets      BOOLEAN,           -- ice pellets, sleet, snow pellets or small hail
  haze_smoke       BOOLEAN,
  PRIMARY KEY (airport, date)
)")

run("
  INSERT INTO weather
  SELECT
    s.airport,
    CAST(w.DATE AS DATE),
    w.STATION,
    w.NAME,
    CAST(w.PRCP AS DOUBLE), CAST(w.SNOW AS DOUBLE), CAST(w.SNWD AS DOUBLE),
    CAST(w.AWND AS DOUBLE), CAST(w.WSF2 AS DOUBLE), CAST(w.WSF5 AS DOUBLE),
    to_int(w.TMAX), to_int(w.TMIN),
    coalesce(trim(w.WT01) = '1', FALSE),
    coalesce(trim(w.WT03) = '1', FALSE),
    coalesce(trim(w.WT04) = '1', FALSE),
    coalesce(trim(w.WT08) = '1', FALSE)
  FROM read_csv('data/raw/weather/ghcnd_daily_2025.csv', all_varchar = true) AS w
  JOIN read_csv('data/raw/weather/airport_station.csv', all_varchar = true) AS s
    ON w.STATION = s.station_id")


# -----------------------------------------------------------------------------
# 3. asrs
# -----------------------------------------------------------------------------
# The file has two header rows; the real column names are on the second, so
# skip = 1. Columns that appear twice (two aircraft, two reporters) get a "_1"
# suffix from DuckDB; we keep aircraft 1 and both narratives.
# NASA hides most locations as "ZZZ"; those become a missing airport.
# A report at an airport ("ORD.Airport") or its control tower ("ORD.Tower") gets
# that airport; approach control ("PHL.TRACON") and en-route centers ("ZNY.ARTCC")
# cover whole regions, so they get none.

run("
CREATE TABLE asrs (
  acn                  INTEGER PRIMARY KEY, -- NASA report number
  month                DATE,                -- first day of the month of the incident
  local_time           VARCHAR,             -- e.g. '0601-1200'
  locale               VARCHAR,             -- raw location, e.g. 'ORD.Airport', 'ZZZ.ARTCC'
  airport              VARCHAR,             -- airport code when known, else missing
  state                VARCHAR,
  flight_conditions    VARCHAR,             -- VMC / IMC / mixed
  weather_elements     VARCHAR,             -- NASA's coded weather, mostly empty
  light                VARCHAR,             -- daylight, night, ...
  aircraft_operator    VARCHAR,
  make_model           VARCHAR,
  flight_phase         VARCHAR,
  reporter_function    VARCHAR,             -- captain, first officer, controller, ...
  anomaly              VARCHAR,
  contributing_factors VARCHAR,
  primary_problem      VARCHAR,
  result               VARCHAR,
  narrative            VARCHAR,             -- the reporter's own words
  narrative_2          VARCHAR,             -- a second reporter's account, if any
  synopsis             VARCHAR              -- NASA analyst's 1-2 sentence summary
)")

run("
  INSERT INTO asrs
  SELECT
    CAST(ACN AS INTEGER),
    CAST(strptime(Date || '01', '%Y%m%d') AS DATE),
    to_text(\"Local Time Of Day\"),
    to_text(\"Locale Reference\"),
    CASE WHEN split_part(split_part(\"Locale Reference\", ';', 1), '.', 2) IN ('Airport', 'Tower')
          AND NOT starts_with(\"Locale Reference\", 'ZZZ')
         THEN split_part(\"Locale Reference\", '.', 1) END,
    to_text(\"State Reference\"),
    to_text(\"Flight Conditions\"),
    to_text(\"Weather Elements / Visibility\"),
    to_text(Light),
    to_text(\"Aircraft Operator\"),
    to_text(\"Make Model Name\"),
    to_text(\"Flight Phase\"),
    to_text(\"Function\"),
    to_text(Anomaly),
    to_text(\"Contributing Factors / Situations\"),
    to_text(\"Primary Problem\"),
    to_text(Result),
    to_text(Narrative),
    to_text(Narrative_1),
    to_text(Synopsis)
  FROM read_csv('data/raw/text/asrs_2025_part121.csv', skip = 1, all_varchar = true)
  WHERE ACN IS NOT NULL")


# -----------------------------------------------------------------------------
# 4. Checks
# -----------------------------------------------------------------------------

cat("\n--- Rows per table\n")
print(dbGetQuery(con, "
  SELECT 'flights' AS tbl, count(*) AS n_rows FROM flights UNION ALL
  SELECT 'weather', count(*) FROM weather UNION ALL
  SELECT 'asrs',    count(*) FROM asrs"))

cat("\n--- Flights per month\n")
print(dbGetQuery(con, "
  SELECT month(flight_date) AS month, count(*) AS flights,
         sum(cancelled::INT) AS cancelled, sum(diverted::INT) AS diverted
  FROM flights GROUP BY 1 ORDER BY 1"))

cat("\n--- Missing values in key flight columns\n")
print(dbGetQuery(con, "
  SELECT count(*) AS n,
         count(tail_number) AS n_tail_number,
         count(dep_delay)   AS n_dep_delay,
         count(arr_delay)   AS n_arr_delay,
         count(carrier_delay) AS n_delay_causes
  FROM flights"))

cat("\n--- Flights at the 30 weather airports that find their day's weather\n")
print(dbGetQuery(con, "
  SELECT count(*) AS flights_at_30_airports,
         count(w.date) AS matched_to_weather
  FROM flights f
  LEFT JOIN weather w ON f.origin = w.airport AND f.flight_date = w.date
  WHERE f.origin IN (SELECT DISTINCT airport FROM weather)"))

cat("\n--- ASRS reports with a known airport\n")
print(dbGetQuery(con, "
  SELECT count(*) AS reports, count(airport) AS with_airport,
         count(airport) FILTER (WHERE airport IN (SELECT DISTINCT airport FROM weather)) AS at_30_airports
  FROM asrs"))

dbDisconnect(con, shutdown = TRUE)
cat("\nDone:", db_file, "(", round(file.size(db_file) / 1e6), "MB )\n")
