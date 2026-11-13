# =============================================================================
# 02_build_db.R - Build the DuckDB database from the raw files
# =============================================================================
#
# Run from the project folder, after R/01_download.R.
# Creates data/project.duckdb with six tables:
#
#   storms    one row per storm event, 1996-2025 (NOAA)              ~1.78M rows
#   episodes  one row per storm episode (a storm system), with its
#             narrative (NOAA)                                       ~394,000 rows
#   fema      one row per county in a federal disaster declaration,
#             1953-today (FEMA)                                      ~70,000 rows
#   states    one row per state, with population (Census)            52 rows
#   event_groups  NOAA's 56 event types sorted into 10 groups         56 rows
#   cpi       consumer price index per year, to convert damage to
#             2025 dollars (BLS)                                     30 rows
#
# and three views for the flipped class problems: main_data, second_data,
# clean_data.
#
# Rules (see PROJECT_PLAN.md):
#   - keep only useful columns, give them clear names and proper types
#   - keep EVERY row: analyses filter for their own questions
#   - never edit the files in data/raw/
#
# The database is rebuilt from scratch each time. Takes about a minute.
# Packages: DBI, duckdb
# =============================================================================

library(DBI)

db_file <- "data/project.duckdb"

if (!dir.exists("data/raw")) {
  stop("Run this script from the project folder (the one that contains data/ and R/). ",
       "Current folder: ", getwd())
}

unlink(c(db_file, paste0(db_file, ".wal")))
con <- dbConnect(duckdb::duckdb(), dbdir = db_file)
run <- function(sql, ...) invisible(dbExecute(con, sql, ...))

run("CREATE MACRO to_int(x)  AS CAST(round(CAST(x AS DOUBLE)) AS INTEGER)")
run("CREATE MACRO to_text(x) AS NULLIF(trim(x), '')")

# NOAA writes damage as text with a unit: '50.00K', '1.2M', '3B' (thousand,
# million, billion dollars), or a plain number. A blank means not reported.
# Anything else (one crop value is '0T') becomes missing.
run("
CREATE MACRO to_usd(x) AS
  CASE WHEN regexp_matches(trim(x), '^[0-9.]+[KMB]?$')
       THEN CAST(regexp_extract(trim(x), '^[0-9.]+') AS DOUBLE) *
            CASE right(trim(x), 1) WHEN 'K' THEN 1e3 WHEN 'M' THEN 1e6 WHEN 'B' THEN 1e9 ELSE 1 END
  END")

# NOAA's older files have quotes inside quoted fields (e.g. "S OF "7 MILE" BRIDGE"),
# which strict CSV parsing rejects. strict_mode = false reads them anyway; the row
# count still matches the number of records in each file.
storm_files <- "data/raw/storms/*.csv.gz"
n_files <- length(list.files("data/raw/storms", pattern = "\\.csv\\.gz$"))
if (n_files != 30) warning("Expected 30 storm files, found ", n_files)


# -----------------------------------------------------------------------------
# 1. storms
# -----------------------------------------------------------------------------
# One row per event: one event type in one county or forecast zone. A single
# storm system (an "episode") usually has many events.
# Locations: NOAA records some events by county (cz_type 'C') and others by
# National Weather Service forecast zone (cz_type 'Z'). Zones are not counties,
# so county_fips is filled in only for county events.

run("
CREATE TABLE storms (
  event_id           INTEGER PRIMARY KEY,
  episode_id         INTEGER,           -- links to episodes
  event_type         VARCHAR NOT NULL,  -- e.g. 'Tornado', 'Flash Flood', 'Hail' (56 types)
  begin_date         DATE    NOT NULL,
  begin_time         VARCHAR,           -- 'hhmm' local time, text to keep the leading zero
  begin_hour         TINYINT,           -- 0-23
  end_date           DATE,
  end_time           VARCHAR,
  timezone           VARCHAR,           -- e.g. 'CST-6'
  year               SMALLINT,
  month              TINYINT,
  state              VARCHAR,           -- full name in capitals, e.g. 'TEXAS'
  state_fips         VARCHAR,           -- 2 digits, e.g. '48'
  cz_type            VARCHAR,           -- 'C' county, 'Z' forecast zone, 'M' marine zone
  cz_fips            VARCHAR,           -- 3 digits, county or zone number within the state
  cz_name            VARCHAR,           -- county or zone name
  county_fips        VARCHAR,           -- 5 digits (state + county), county events only
  wfo                VARCHAR,           -- National Weather Service office that wrote the report
  injuries_direct    INTEGER,
  injuries_indirect  INTEGER,
  deaths_direct      INTEGER,
  deaths_indirect    INTEGER,
  damage_property_usd DOUBLE,           -- dollars, not adjusted for inflation; missing = not reported
  damage_crops_usd   DOUBLE,
  source             VARCHAR,           -- who reported it: 'Trained Spotter', 'Law Enforcement', ...
  magnitude          DOUBLE,            -- wind speed (knots) or hail size (inches)
  magnitude_type     VARCHAR,           -- 'EG' estimated gust, 'MG' measured gust, ...
  flood_cause        VARCHAR,
  tor_f_scale        VARCHAR,           -- tornado strength: 'F0'-'F5' before 2007, 'EF0'-'EF5' after
  tor_length_mi      DOUBLE,
  tor_width_yd       DOUBLE,
  begin_location     VARCHAR,           -- nearest town
  begin_lat          DOUBLE,
  begin_lon          DOUBLE,
  end_lat            DOUBLE,
  end_lon            DOUBLE,
  event_narrative    VARCHAR            -- what happened at this place, written by the forecaster
)")

run("
  INSERT INTO storms
  SELECT
    CAST(EVENT_ID AS INTEGER),
    CAST(EPISODE_ID AS INTEGER),
    EVENT_TYPE,
    make_date(CAST(substr(BEGIN_YEARMONTH, 1, 4) AS INTEGER),
              CAST(substr(BEGIN_YEARMONTH, 5, 2) AS INTEGER), CAST(BEGIN_DAY AS INTEGER)),
    lpad(BEGIN_TIME, 4, '0'),
    CAST(CAST(BEGIN_TIME AS INTEGER) // 100 AS TINYINT),
    make_date(CAST(substr(END_YEARMONTH, 1, 4) AS INTEGER),
              CAST(substr(END_YEARMONTH, 5, 2) AS INTEGER), CAST(END_DAY AS INTEGER)),
    lpad(END_TIME, 4, '0'),
    to_text(CZ_TIMEZONE),
    CAST(YEAR AS SMALLINT),
    CAST(substr(BEGIN_YEARMONTH, 5, 2) AS TINYINT),
    to_text(STATE),
    lpad(STATE_FIPS, 2, '0'),
    CZ_TYPE,
    lpad(CZ_FIPS, 3, '0'),
    to_text(CZ_NAME),
    CASE WHEN CZ_TYPE = 'C' THEN lpad(STATE_FIPS, 2, '0') || lpad(CZ_FIPS, 3, '0') END,
    to_text(WFO),
    to_int(INJURIES_DIRECT), to_int(INJURIES_INDIRECT),
    to_int(DEATHS_DIRECT),   to_int(DEATHS_INDIRECT),
    to_usd(DAMAGE_PROPERTY), to_usd(DAMAGE_CROPS),
    to_text(SOURCE),
    CAST(MAGNITUDE AS DOUBLE), to_text(MAGNITUDE_TYPE),
    to_text(FLOOD_CAUSE),
    to_text(TOR_F_SCALE), CAST(TOR_LENGTH AS DOUBLE), CAST(TOR_WIDTH AS DOUBLE),
    to_text(BEGIN_LOCATION),
    CAST(BEGIN_LAT AS DOUBLE), CAST(BEGIN_LON AS DOUBLE),
    CAST(END_LAT AS DOUBLE),   CAST(END_LON AS DOUBLE),
    to_text(EVENT_NARRATIVE)
  FROM read_csv(?, all_varchar = true, union_by_name = true, strict_mode = false)",
  params = list(storm_files))


# -----------------------------------------------------------------------------
# 2. episodes
# -----------------------------------------------------------------------------
# NOAA repeats the episode narrative (the story of the whole storm system) on
# every event of the episode, so it is stored once here. For 70 episodes the
# repeated text differs slightly between events; we keep the one on the
# episode's first event (lowest event_id).

run("
CREATE TABLE episodes (
  episode_id         INTEGER PRIMARY KEY,
  episode_narrative  VARCHAR            -- missing for episodes NOAA wrote no story for
)")

run("
  INSERT INTO episodes
  SELECT
    CAST(EPISODE_ID AS INTEGER),
    to_text(arg_min(EPISODE_NARRATIVE, CAST(EVENT_ID AS INTEGER))
            FILTER (WHERE to_text(EPISODE_NARRATIVE) IS NOT NULL))
  FROM read_csv(?, all_varchar = true, union_by_name = true, strict_mode = false)
  WHERE EPISODE_ID IS NOT NULL
  GROUP BY 1",
  params = list(storm_files))


# -----------------------------------------------------------------------------
# 3. fema
# -----------------------------------------------------------------------------
# One row per area (usually a county) included in a declaration. A county code
# of '000' means the declaration covers the whole state; those rows get no
# county_fips. Declaration types: DR major disaster, EM emergency,
# FM fire management.

run("
CREATE TABLE fema (
  id                 VARCHAR PRIMARY KEY, -- FEMA's record id
  disaster_number    INTEGER NOT NULL,
  declaration        VARCHAR,             -- e.g. 'DR-4332-TX'
  declaration_type   VARCHAR,             -- 'DR', 'EM' or 'FM'
  declaration_date   DATE,
  incident_type      VARCHAR,             -- e.g. 'Hurricane', 'Severe Storm', 'Flood'
  title              VARCHAR,             -- e.g. 'HURRICANE HARVEY'
  incident_begin     DATE,
  incident_end       DATE,                -- missing while the incident is ongoing
  state              VARCHAR,             -- 2-letter code, e.g. 'TX'
  state_fips         VARCHAR,             -- matches storms.state_fips
  county_fips        VARCHAR,             -- 5 digits, matches storms.county_fips
  designated_area    VARCHAR,             -- e.g. 'Harris (County)'
  individual_assistance BOOLEAN,          -- aid to households
  public_assistance  BOOLEAN,             -- aid to local governments for repairs
  hazard_mitigation  BOOLEAN
)")

run("
  INSERT INTO fema
  SELECT
    id,
    CAST(disasterNumber AS INTEGER),
    femaDeclarationString,
    declarationType,
    CAST(substr(declarationDate, 1, 10) AS DATE),
    incidentType,
    to_text(declarationTitle),
    CAST(substr(incidentBeginDate, 1, 10) AS DATE),
    CAST(substr(incidentEndDate, 1, 10) AS DATE),
    state,
    fipsStateCode,
    CASE WHEN fipsCountyCode <> '000' THEN fipsStateCode || fipsCountyCode END,
    to_text(designatedArea),
    CAST(CAST(iaProgramDeclared AS INTEGER) AS BOOLEAN),
    CAST(CAST(paProgramDeclared AS INTEGER) AS BOOLEAN),
    CAST(CAST(hmProgramDeclared AS INTEGER) AS BOOLEAN)
  FROM read_csv('data/raw/fema/DisasterDeclarationsSummaries.csv', all_varchar = true)")


# -----------------------------------------------------------------------------
# 4. states
# -----------------------------------------------------------------------------
# One row per state (50 states, DC, Puerto Rico), from data/states.csv, which
# R/01_download.R makes from the Census file. Joins to storms by state name:
# the codes differ for Puerto Rico (99 in NOAA, 72 in the Census). NOAA's
# lakes, coastal waters and other territories have no row here.

run("
CREATE TABLE states (
  state_fips  VARCHAR PRIMARY KEY,  -- Census code, e.g. '48'
  state       VARCHAR NOT NULL,     -- capitals, as in storms.state: 'TEXAS'
  state_name  VARCHAR NOT NULL,     -- 'Texas'
  region      VARCHAR,              -- Census region; missing for Puerto Rico
  division    VARCHAR,
  pop_2020    BIGINT, pop_2021 BIGINT, pop_2022 BIGINT,
  pop_2023    BIGINT, pop_2024 BIGINT, pop_2025 BIGINT
)")
run("INSERT INTO states BY NAME
     SELECT * FROM read_csv('data/states.csv', types = {'state_fips': 'VARCHAR'})")


# -----------------------------------------------------------------------------
# 5. event_groups
# -----------------------------------------------------------------------------
# NOAA's 56 event types, sorted into 10 groups for charts: some types are near
# duplicates ('Heat' and 'Excessive Heat') and many are tiny ('Northern Lights',
# 8 events). Every event type has exactly one group (checked below).
#   storms s JOIN event_groups g USING (event_type)

groups <- list(
  "Heat"                 = c("Heat", "Excessive Heat"),
  "Flood"                = c("Flash Flood", "Flood", "Heavy Rain", "Debris Flow",
                             "Lakeshore Flood"),
  "Tornado"              = c("Tornado", "Funnel Cloud", "Waterspout", "Dust Devil"),
  "Thunderstorm"         = c("Thunderstorm Wind", "Hail", "Lightning"),
  "Hurricane & tropical" = c("Hurricane (Typhoon)", "Tropical Storm",
                             "Tropical Depression", "Storm Surge/Tide"),
  "Winter & cold"        = c("Winter Storm", "Winter Weather", "Heavy Snow", "Blizzard",
                             "Ice Storm", "Lake-Effect Snow", "Sleet", "Freezing Fog",
                             "Cold/Wind Chill", "Extreme Cold/Wind Chill",
                             "Frost/Freeze", "Avalanche"),
  "Wind"                 = c("High Wind", "Strong Wind"),
  "Coast & sea"          = c("Rip Current", "High Surf", "Sneakerwave", "Coastal Flood",
                             "Astronomical Low Tide", "Seiche", "Tsunami",
                             "Marine Thunderstorm Wind", "Marine Hail", "Marine High Wind",
                             "Marine Strong Wind", "Marine Lightning", "Marine Dense Fog",
                             "Marine Hurricane/Typhoon", "Marine Tropical Storm",
                             "Marine Tropical Depression"),
  "Fire & drought"       = c("Wildfire", "Drought", "Dust Storm", "Dense Smoke"),
  "Other"                = c("Dense Fog", "Volcanic Ash", "Volcanic Ashfall",
                             "Northern Lights")
)
event_groups <- data.frame(event_type  = unlist(groups, use.names = FALSE),
                           event_group = rep(names(groups), lengths(groups)))

run("
CREATE TABLE event_groups (
  event_type   VARCHAR PRIMARY KEY,   -- as in storms.event_type
  event_group  VARCHAR NOT NULL       -- one of 10 groups, e.g. 'Heat', 'Flood'
)")
dbAppendTable(con, "event_groups", event_groups)


# -----------------------------------------------------------------------------
# 6. cpi
# -----------------------------------------------------------------------------
# The consumer price index (CPI-U, yearly average) from data/cpi.csv, which
# R/01_download.R makes from the BLS files. to_2025 converts dollars of that
# year to 2025 dollars: $1 of damage in 1996 is about $2.05 in 2025 dollars.
#   storms s JOIN cpi USING (year)   then   damage * to_2025

run("
CREATE TABLE cpi (
  year     INTEGER PRIMARY KEY,
  cpi      DOUBLE NOT NULL,   -- index, 1982-84 = 100
  to_2025  DOUBLE NOT NULL    -- multiply that year's dollars by this
)")
run("
INSERT INTO cpi
SELECT year, cpi, (SELECT cpi FROM read_csv('data/cpi.csv') WHERE year = 2025) / cpi
FROM read_csv('data/cpi.csv')")


# -----------------------------------------------------------------------------
# 7. Views for the flipped class problems (Modules 8 and 9)
# -----------------------------------------------------------------------------
# main_data and second_data are the course's names for our two datasets.
# clean_data is our cleaned view (Module 8, Part 2, C1), with join_key, the
# cleaned state name that joins to states (Module 9, E2):
#   clean_data c JOIN states s ON c.join_key = lower(s.state_name)

run("CREATE VIEW main_data   AS SELECT * FROM storms")
run("CREATE VIEW second_data AS SELECT * FROM states")
run("
CREATE VIEW clean_data AS
SELECT event_id, episode_id, event_type, state, state_fips, cz_name,
       begin_date, year, month,
       CAST(date_trunc('month', begin_date) AS DATE) AS month_date,
       injuries_direct, injuries_indirect, deaths_direct, deaths_indirect,
       damage_property_usd, damage_crops_usd, magnitude, tor_f_scale,
       begin_lat, begin_lon,
       CASE
         WHEN damage_property_usd IS NULL THEN NULL
         WHEN damage_property_usd = 0 THEN 'none'
         WHEN damage_property_usd < 10000 THEN 'under 10k'
         WHEN damage_property_usd < 1000000 THEN '10k to 1M'
         ELSE '1M and over'
       END AS damage_band,
       lower(regexp_replace(trim(state), '\\s+', ' ', 'g')) AS join_key
FROM main_data")


# -----------------------------------------------------------------------------
# 8. Checks
# -----------------------------------------------------------------------------

cat("\n--- Rows per table\n")
print(dbGetQuery(con, "
  SELECT 'storms' AS tbl, count(*) AS n_rows FROM storms UNION ALL
  SELECT 'episodes', count(*) FROM episodes UNION ALL
  SELECT 'fema',     count(*) FROM fema UNION ALL
  SELECT 'states',   count(*) FROM states UNION ALL
  SELECT 'event_groups', count(*) FROM event_groups UNION ALL
  SELECT 'cpi',      count(*) FROM cpi"))

cat("\n--- Event types without a group (should be none)\n")
print(dbGetQuery(con, "
  SELECT DISTINCT event_type FROM storms
  WHERE event_type NOT IN (SELECT event_type FROM event_groups)"))

cat("\n--- Storm events that find their state (by name)\n")
print(dbGetQuery(con, "
  SELECT count(*) AS events, count(s.state_fips) AS matched_to_state
  FROM clean_data c LEFT JOIN states s ON c.join_key = lower(s.state_name)"))

cat("\n--- Storm events per year\n")
print(dbGetQuery(con, "
  SELECT year, count(*) AS events, sum(deaths_direct) AS deaths,
         round(sum(damage_property_usd) / 1e9, 1) AS property_damage_billion
  FROM storms GROUP BY 1 ORDER BY 1"))

cat("\n--- How much is filled in\n")
print(dbGetQuery(con, "
  SELECT count(*) AS events,
         count(event_narrative)     AS with_event_narrative,
         count(damage_property_usd) AS with_property_damage,
         count(county_fips)         AS with_county,
         count(begin_lat)           AS with_lat_lon
  FROM storms"))
print(dbGetQuery(con, "
  SELECT count(*) AS episodes, count(episode_narrative) AS with_episode_narrative
  FROM episodes"))

cat("\n--- Every storm event finds its episode\n")
print(dbGetQuery(con, "
  SELECT count(*) AS events, count(e.episode_id) AS matched_to_episode
  FROM storms s LEFT JOIN episodes e USING (episode_id)"))

cat("\n--- County storm events that fall inside a FEMA declaration for that county\n")
print(dbGetQuery(con, "
  SELECT count(*) AS county_events,
         count(*) FILTER (WHERE EXISTS (
           SELECT 1 FROM fema f
           WHERE f.county_fips = s.county_fips
             AND s.begin_date BETWEEN f.incident_begin AND coalesce(f.incident_end, f.incident_begin)
         )) AS in_fema_declaration
  FROM storms s WHERE s.county_fips IS NOT NULL"))

dbDisconnect(con, shutdown = TRUE)
cat("\nDone:", db_file, "(", round(file.size(db_file) / 1e6), "MB )\n")
