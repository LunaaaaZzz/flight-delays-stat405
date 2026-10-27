# =============================================================================
# 01_download.R - Download the raw data
# =============================================================================
#
# Run this once, from the project folder (flight_delays/), e.g. by opening
# flight_delays.Rproj or with setwd("path/to/flight_delays").
#
# What it does:
#   1. Flights (BTS): downloads the 12 monthly files of 2025 into data/raw/bts/
#   2. Weather (NOAA): downloads daily weather for the 30 airports into
#      data/raw/weather/, using data/raw/weather/airport_station.csv
#   3. Safety reports (NASA ASRS): cannot be scripted; see the note at the end
#
# Files that already exist are skipped, so it is safe to run again.
# Uses base R only: no packages needed.
# =============================================================================

options(timeout = 1200)   # the flight files are ~30 MB each; the default 60 s is too short

year <- 2025

if (!dir.exists("data/raw")) {
  stop("Run this script from the project folder (flight_delays/). ",
       "Current folder: ", getwd())
}


# -----------------------------------------------------------------------------
# 1. Flights - BTS On-Time Performance, prezipped monthly files
# -----------------------------------------------------------------------------

bts_dir <- "data/raw/bts"
dir.create(bts_dir, recursive = TRUE, showWarnings = FALSE)

for (m in 1:12) {
  dest <- file.path(bts_dir, sprintf("%d_%02d.zip", year, m))
  if (file.exists(dest)) {
    cat("Already have", dest, "\n")
    next
  }
  url <- sprintf(paste0("https://transtats.bts.gov/PREZIP/",
                        "On_Time_Reporting_Carrier_On_Time_Performance_1987_present_%d_%d.zip"),
                 year, m)
  cat("Downloading", dest, "...\n")
  ok <- tryCatch(download.file(url, dest, mode = "wb", quiet = TRUE) == 0,
                 error = function(e) FALSE)
  if (!ok) {
    unlink(dest)   # do not leave a half-downloaded file behind
    warning("Could not download month ", m, ". Run the script again later.")
  }
}

# Check: each zip opens and holds one CSV
for (z in list.files(bts_dir, pattern = "\\.zip$", full.names = TRUE)) {
  files <- tryCatch(unzip(z, list = TRUE)$Name, error = function(e) character(0))
  if (!any(grepl("\\.csv$", files))) warning(z, " looks broken. Delete it and run again.")
}


# -----------------------------------------------------------------------------
# 2. Weather - NOAA GHCN-Daily, 30 airport stations
# -----------------------------------------------------------------------------

weather_file <- "data/raw/weather/ghcnd_daily_2025.csv"

if (file.exists(weather_file)) {
  cat("Already have", weather_file, "\n")
} else {
  stations <- read.csv("data/raw/weather/airport_station.csv")
  url <- paste0(
    "https://www.ncei.noaa.gov/access/services/data/v1",
    "?dataset=daily-summaries",
    "&stations=", paste(stations$station_id, collapse = ","),
    "&startDate=", year, "-01-01&endDate=", year, "-12-31",
    "&dataTypes=PRCP,SNOW,SNWD,AWND,WSF2,WSF5,TMAX,TMIN,WT01,WT03,WT04,WT08",
    "&format=csv&units=standard&includeStationName=true")
  cat("Downloading", weather_file, "...\n")
  download.file(url, weather_file, mode = "wb", quiet = TRUE)
}


# -----------------------------------------------------------------------------
# 3. Safety reports - NASA ASRS (manual download)
# -----------------------------------------------------------------------------
# The ASRS search tool has no download link, so this step is done by hand:
#   1. https://asrs.arc.nasa.gov/search/database.html -> Start Search
#   2. Add "Date of Incident" between January-2025 and December-2025
#   3. Add "Federal Aviation Regs (FAR) Part" = Part 121
#   4. Run Search -> Export Results -> Comma Separated File (CSV)
#   5. Save as data/raw/text/asrs_2025_part121.csv
# The file is in the repository, so this is only needed to re-create it.

if (!file.exists("data/raw/text/asrs_2025_part121.csv")) {
  warning("data/raw/text/asrs_2025_part121.csv is missing. See the steps above.")
}

cat("\nDone. Next: run R/02_build_db.R\n")
