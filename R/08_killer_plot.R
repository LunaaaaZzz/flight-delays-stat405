# =============================================================================
# 08_killer_plot.R - The Killer Plot
# =============================================================================
#
# 1. Makes data/killer_plot_data.csv from the database: one row per state,
#    year and storm group, with deaths, injuries and damage (2025 dollars).
#    This small file (on GitHub) is all the Shiny app needs, so the app runs
#    without the database.
# 2. Draws the Killer Plot (R/killer_plot_functions.R, grid only) for a few
#    choices and saves them to output/killer_plot/.
#
# Run from the project folder, after R/02_build_db.R. If the database is not
# there, step 1 is skipped and the existing CSV is used.
#
# Packages: DBI, duckdb (step 1 only); grid (comes with R)
# =============================================================================

source("R/killer_plot_functions.R")

data_file <- "data/killer_plot_data.csv"


# -----------------------------------------------------------------------------
# 1. The data
# -----------------------------------------------------------------------------

if (file.exists("data/project.duckdb")) {
  library(DBI)
  con <- dbConnect(duckdb::duckdb(shared_home = FALSE),
                   dbdir = "data/project.duckdb", read_only = TRUE)
  kp <- dbGetQuery(con, "
    SELECT st.state_name, s.year, g.event_group,
           sum(coalesce(s.deaths_direct, 0) + coalesce(s.deaths_indirect, 0))     AS deaths,
           sum(coalesce(s.injuries_direct, 0) + coalesce(s.injuries_indirect, 0)) AS injuries,
           round(sum((coalesce(s.damage_property_usd, 0) + coalesce(s.damage_crops_usd, 0))
                     * c.to_2025))                                                AS damage
    FROM storms s
    JOIN event_groups g USING (event_type)
    JOIN cpi c USING (year)
    JOIN states st ON lower(trim(s.state)) = lower(st.state_name)
    GROUP BY 1, 2, 3
    ORDER BY 1, 2, 3")
  dbDisconnect(con, shutdown = TRUE)
  write.csv(kp, data_file, row.names = FALSE)
  cat("Wrote", data_file, ":", nrow(kp), "rows\n")
} else {
  cat("No database: using the existing", data_file, "\n")
}

kp     <- read.csv(data_file)
states <- read.csv("data/states.csv", colClasses = c(state_fips = "character"))


# -----------------------------------------------------------------------------
# 2. The plots
# -----------------------------------------------------------------------------

out_dir <- "output/killer_plot"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

save_killer <- function(group, measure, name) {
  f <- file.path(out_dir, paste0(name, ".png"))
  png(f, width = 11, height = 8, units = "in", res = 150)
  s <- killer_plot(kp, states, group, measure)
  dev.off()
  cat("Saved", f, "\n")
  invisible(s)
}

s <- save_killer("All storms", "deaths",   "killer_plot_all_deaths")
cat("\n=== States with the highest death rate\n")
print(head(s[order(-s$rate), c("state_name", "total", "rate", "top_group")], 8), digits = 3,
      row.names = FALSE)

save_killer("All storms", "damage",   "killer_plot_all_damage")
save_killer("Heat",       "deaths",   "killer_plot_heat_deaths")
save_killer("Tornado",    "injuries", "killer_plot_tornado_injuries")

cat("\nDone. Plots are in", out_dir, "\n")
