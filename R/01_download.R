# =============================================================================
# 01_download.R - Download the raw data
# =============================================================================
#
# Run this once, from the project folder (the one that contains data/ and R/),
# e.g. by opening the RStudio project or with setwd("path/to/the/folder").
#
# What it does:
#   1. Storm events (NOAA): downloads one "details" file per year, 1996-2025,
#      into data/raw/storms/
#   2. Disaster declarations (FEMA): downloads the full list of federal disaster
#      declarations into data/raw/fema/
#   3. State population (Census): downloads the state population estimates
#      into data/raw/census/
#   4. Writes data/states.csv, one clean row per state, from the Census file
#   5. Consumer price index (BLS): downloads the yearly averages into
#      data/raw/cpi/ and writes data/cpi.csv, to convert damage to 2025 dollars
#
# Files that already exist are skipped, so it is safe to run again.
# Uses base R only: no packages needed.
# =============================================================================

options(timeout = 1200)   # the storm files are up to ~16 MB each

years <- 1996:2025        # 1996 = first year NOAA recorded all event types and narratives

if (!dir.exists("data/raw")) {
  stop("Run this script from the project folder (the one that contains data/ and R/). ",
       "Current folder: ", getwd())
}


# -----------------------------------------------------------------------------
# 1. Storm events - NOAA Storm Events Database, yearly details files
# -----------------------------------------------------------------------------
# File names look like StormEvents_details-ftp_v1.0_d2025_c20260819.csv.gz:
# d2025 is the year of the storms, c20260819 the date NOAA last re-created the
# file. NOAA re-creates files now and then, so we read the current names from
# the folder listing instead of hard-coding them.

storm_url <- "https://www.ncei.noaa.gov/pub/data/swdi/stormevents/csvfiles/"
storm_dir <- "data/raw/storms"
dir.create(storm_dir, recursive = TRUE, showWarnings = FALSE)

listing <- paste(readLines(storm_url, warn = FALSE), collapse = "\n")
online  <- unique(regmatches(listing, gregexpr(
  "StormEvents_details-ftp_v1\\.0_d[0-9]{4}_c[0-9]{8}\\.csv\\.gz", listing))[[1]])

for (y in years) {
  have <- list.files(storm_dir, pattern = paste0("_d", y, "_c"))
  if (length(have) > 0) {
    cat("Already have", have[1], "\n")
    next
  }
  f <- grep(paste0("_d", y, "_c"), online, value = TRUE)
  if (length(f) != 1) {
    warning("No file for ", y, " in the NOAA folder listing.")
    next
  }
  dest <- file.path(storm_dir, f)
  cat("Downloading", f, "...\n")
  ok <- tryCatch(download.file(paste0(storm_url, f), dest, mode = "wb", quiet = TRUE) == 0,
                 error = function(e) FALSE)
  if (!ok) {
    unlink(dest)   # do not leave a half-downloaded file behind
    warning("Could not download ", y, ". Run the script again later.")
  }
}


# -----------------------------------------------------------------------------
# 2. Disaster declarations - OpenFEMA, Disaster Declarations Summaries (v2)
# -----------------------------------------------------------------------------
# One row per county (or tribal area) included in a federal declaration.

fema_dir  <- "data/raw/fema"
fema_file <- file.path(fema_dir, "DisasterDeclarationsSummaries.csv")
dir.create(fema_dir, recursive = TRUE, showWarnings = FALSE)

if (file.exists(fema_file)) {
  cat("Already have", fema_file, "\n")
} else {
  cat("Downloading", fema_file, "...\n")
  download.file("https://www.fema.gov/api/open/v2/DisasterDeclarationsSummaries.csv",
                fema_file, mode = "wb", quiet = TRUE)
}


# -----------------------------------------------------------------------------
# 3. State population - Census Bureau, population estimates, Vintage 2025
# -----------------------------------------------------------------------------
# One row per state, plus rows for the U.S. and its regions and divisions.

census_dir  <- "data/raw/census"
census_file <- file.path(census_dir, "NST-EST2025-ALLDATA.csv")
dir.create(census_dir, recursive = TRUE, showWarnings = FALSE)

if (file.exists(census_file)) {
  cat("Already have", census_file, "\n")
} else {
  cat("Downloading", census_file, "...\n")
  download.file(paste0("https://www2.census.gov/programs-surveys/popest/datasets/",
                       "2020-2025/state/totals/NST-EST2025-ALLDATA.csv"),
                census_file, mode = "wb", quiet = TRUE)
}


# -----------------------------------------------------------------------------
# 4. data/states.csv - one row per state, made from the Census file
# -----------------------------------------------------------------------------
# Keeps the 50 states, DC and Puerto Rico (SUMLEV 040), with clear column names.
# `state` is the name in capitals, written as in the storm data ('NEW YORK');
# `state_fips` is the 2-digit code that joins to storms.state_fips.

census <- read.csv(census_file, colClasses = "character")
census <- census[census$SUMLEV == "040", ]

regions   <- c("1" = "Northeast", "2" = "Midwest", "3" = "South", "4" = "West")
divisions <- c("1" = "New England", "2" = "Middle Atlantic",
               "3" = "East North Central", "4" = "West North Central",
               "5" = "South Atlantic", "6" = "East South Central",
               "7" = "West South Central", "8" = "Mountain", "9" = "Pacific")

states <- data.frame(
  state_fips = census$STATE,
  state      = toupper(census$NAME),
  state_name = census$NAME,
  region     = unname(regions[census$REGION]),     # missing for Puerto Rico
  division   = unname(divisions[census$DIVISION]),
  pop_2020   = as.integer(census$POPESTIMATE2020),
  pop_2021   = as.integer(census$POPESTIMATE2021),
  pop_2022   = as.integer(census$POPESTIMATE2022),
  pop_2023   = as.integer(census$POPESTIMATE2023),
  pop_2024   = as.integer(census$POPESTIMATE2024),
  pop_2025   = as.integer(census$POPESTIMATE2025)
)
write.csv(states, "data/states.csv", row.names = FALSE, na = "")
cat("Wrote data/states.csv:", nrow(states), "states\n")


# -----------------------------------------------------------------------------
# 5. Consumer price index - Bureau of Labor Statistics, CPI-U, U.S. city average
# -----------------------------------------------------------------------------
# Series CUUR0000SA0 (all items, not seasonally adjusted). Period 'M13' is the
# average of the year. Without a key the BLS API gives at most 10 years per
# request, so we ask three times. data/cpi.csv: one row per year, 1996-2025.

cpi_dir <- "data/raw/cpi"
dir.create(cpi_dir, recursive = TRUE, showWarnings = FALSE)

for (start in c(1996, 2006, 2016)) {
  f <- file.path(cpi_dir, paste0("CUUR0000SA0_", start, "-", start + 9, ".json"))
  if (file.exists(f)) {
    cat("Already have", f, "\n")
    next
  }
  cat("Downloading", f, "...\n")
  download.file(paste0("https://api.bls.gov/publicAPI/v2/timeseries/data/CUUR0000SA0",
                       "?startyear=", start, "&endyear=", start + 9, "&annualaverage=true"),
                f, mode = "wb", quiet = TRUE)
}

cpi_text <- paste(sapply(list.files(cpi_dir, pattern = "\\.json$", full.names = TRUE),
                         function(f) paste(readLines(f, warn = FALSE), collapse = "")),
                  collapse = "")
annual <- regmatches(cpi_text, gregexpr(
  '"year":"[0-9]{4}","period":"M13","periodName":"Annual","value":"[0-9.]+"', cpi_text))[[1]]
cpi <- data.frame(year = as.integer(sub('.*"year":"([0-9]{4})".*', "\\1", annual)),
                  cpi  = as.numeric(sub('.*"value":"([0-9.]+)"', "\\1", annual)))
cpi <- cpi[order(cpi$year), ]
if (!identical(cpi$year, years)) stop("data/cpi.csv: expected one CPI value for each year 1996-2025")
write.csv(cpi, "data/cpi.csv", row.names = FALSE)
cat("Wrote data/cpi.csv:", nrow(cpi), "years\n")

cat("\nStorm files:", length(list.files(storm_dir, pattern = "\\.csv\\.gz$")),
    "of", length(years), "\n")
cat("Done. Next: run R/02_build_db.R\n")
