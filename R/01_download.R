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

cat("\nStorm files:", length(list.files(storm_dir, pattern = "\\.csv\\.gz$")),
    "of", length(years), "\n")
cat("Done. Next: run R/02_build_db.R\n")
