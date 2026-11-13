# =============================================================================
# 03_eda.R - First look at the data
# =============================================================================
#
# Run from the project folder, after R/02_build_db.R.
# Summary tables (printed) and first charts (saved to output/eda/) for each of
# the four research questions, so the group can see the data before the
# analysis scripts 04-07.
#
# Opens the database read-only, so it can run while someone else reads it.
# Damage is in dollars of its own year here; R/05_trends.R adjusts for inflation.
# Packages: DBI, duckdb, ggplot2, scales
# =============================================================================

library(DBI)
library(ggplot2)

if (!file.exists("data/project.duckdb")) {
  stop("data/project.duckdb not found. Run R/02_build_db.R first, from the project folder.")
}

con <- dbConnect(duckdb::duckdb(shared_home = FALSE),
                 dbdir = "data/project.duckdb", read_only = TRUE)
q <- function(sql) dbGetQuery(con, sql)

out_dir <- "output/eda"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# One look for every chart: one blue for a single series, light grid.
blue <- "#2a78d6"
theme_set(theme_minimal(base_size = 11) +
            theme(panel.grid.minor = element_blank(),
                  panel.grid.major = element_line(colour = "#e1e0d9", linewidth = 0.3),
                  plot.title = element_text(face = "bold"),
                  plot.title.position = "plot"))

save_plot <- function(p, name, width = 7, height = 4.5) {
  ggsave(file.path(out_dir, paste0(name, ".png")), p,
         width = width, height = height, dpi = 150, bg = "white")
  cat("Saved", file.path(out_dir, paste0(name, ".png")), "\n")
}

# Deaths and injuries: direct (caused by the storm itself) plus indirect
# (e.g. a car crash on an icy road).
deaths   <- "coalesce(deaths_direct, 0) + coalesce(deaths_indirect, 0)"
injuries <- "coalesce(injuries_direct, 0) + coalesce(injuries_indirect, 0)"
# Damage: property plus crops; a part that was not reported counts as 0 here
damage   <- "coalesce(damage_property_usd, 0) + coalesce(damage_crops_usd, 0)"


# -----------------------------------------------------------------------------
# 0. Overview
# -----------------------------------------------------------------------------

cat("\n=== Overview\n")
print(q(paste0("
  SELECT count(*) AS events, count(DISTINCT episode_id) AS episodes,
         count(DISTINCT event_type) AS event_types,
         min(begin_date) AS first_day, max(begin_date) AS last_day,
         sum(", deaths, ") AS deaths, sum(", injuries, ") AS injuries,
         round(sum(", damage, ") / 1e9) AS damage_billion
  FROM storms")))

cat("\n=== What is missing (share of events)\n")
print(q("
  SELECT round(avg((damage_property_usd IS NULL)::INT), 3) AS no_property_damage,
         round(avg((damage_crops_usd    IS NULL)::INT), 3) AS no_crop_damage,
         round(avg((event_narrative     IS NULL)::INT), 3) AS no_narrative,
         round(avg((begin_lat           IS NULL)::INT), 3) AS no_lat_lon,
         round(avg((county_fips         IS NULL)::INT), 3) AS no_county
  FROM storms"))


# -----------------------------------------------------------------------------
# 1. Q1 What and where
# -----------------------------------------------------------------------------

by_type <- q(paste0("
  SELECT event_type, count(*) AS events,
         sum(", deaths, ") AS deaths, sum(", injuries, ") AS injuries,
         sum(", damage, ") / 1e9 AS damage_billion
  FROM storms GROUP BY 1 ORDER BY deaths DESC"))
cat("\n=== Q1: event types, deadliest first (top 15 of", nrow(by_type), ")\n")
print(head(by_type, 15), digits = 3)

# Top 12 types by each measure, as horizontal bars
top_bars <- function(df, col, title, x_lab, name, n = 12) {
  df <- head(df[order(-df[[col]]), ], n)
  p <- ggplot(df, aes(x = .data[[col]], y = reorder(event_type, .data[[col]]))) +
    geom_col(fill = blue, width = 0.7) +
    scale_x_continuous(labels = scales::comma, expand = expansion(mult = c(0, 0.05))) +
    labs(title = title, x = x_lab, y = NULL,
         caption = "Source: NOAA Storm Events, 1996-2025")
  save_plot(p, name)
}
top_bars(by_type, "deaths", "Heat kills the most people, then tornadoes and flash floods",
         "Deaths, 1996-2025 (direct and indirect)", "q1_deaths_by_type")
top_bars(by_type, "damage_billion", "Hurricanes and flash floods do the most damage",
         "Property and crop damage, 1996-2025 (billion dollars, not inflation-adjusted)",
         "q1_damage_by_type")
top_bars(by_type, "events", "Thunderstorm wind and hail are the most common events",
         "Number of events, 1996-2025", "q1_events_by_type")

# By state, per person: deaths per million residents per year (2020 population)
by_state <- q(paste0("
  SELECT st.state_name, st.region, count(*) AS events,
         sum(", deaths, ") AS deaths,
         sum(", damage, ") / 1e9 AS damage_billion,
         sum(", deaths, ") / 30.0 / st.pop_2020 * 1e6 AS deaths_per_million_per_year
  FROM storms s
  JOIN states st ON lower(trim(s.state)) = lower(st.state_name)  -- by name: see README
  GROUP BY st.state_name, st.region, st.pop_2020
  ORDER BY deaths_per_million_per_year DESC"))
cat("\n=== Q1: states, highest death rate first (top 15)\n")
print(head(by_state, 15), digits = 3)

p <- ggplot(head(by_state, 20),
            aes(x = deaths_per_million_per_year, y = reorder(state_name, deaths_per_million_per_year))) +
  geom_col(fill = blue, width = 0.7) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Arizona and Nevada have the most storm deaths per person",
       x = "Deaths per million residents per year (1996-2025, 2020 population)", y = NULL,
       caption = "Sources: NOAA Storm Events; Census population estimates")
save_plot(p, "q1_death_rate_by_state", height = 5.5)

# When: month and hour
by_month <- q(paste0("
  SELECT month, count(*) AS events, sum(", deaths, ") AS deaths
  FROM storms GROUP BY 1 ORDER BY 1"))
cat("\n=== Q1: by month\n"); print(by_month)

p <- ggplot(by_month, aes(x = factor(month, labels = month.abb), y = events)) +
  geom_col(fill = blue, width = 0.7) +
  scale_y_continuous(labels = scales::comma, expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Storm season peaks in June", x = NULL, y = "Events, 1996-2025",
       caption = "Source: NOAA Storm Events")
save_plot(p, "q1_events_by_month")

by_hour <- q("
  SELECT begin_hour AS hour, count(*) AS events
  FROM storms WHERE begin_hour BETWEEN 0 AND 23 GROUP BY 1 ORDER BY 1")
p <- ggplot(by_hour, aes(x = hour, y = events)) +
  geom_col(fill = blue, width = 0.8) +
  scale_x_continuous(breaks = seq(0, 21, 3)) +
  scale_y_continuous(labels = scales::comma, expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Most storms begin in the late afternoon",
       subtitle = "The midnight bar is mostly droughts and winter storms logged at 00:00 as all-day events",
       x = "Hour the event began (local time)", y = "Events, 1996-2025",
       caption = "Source: NOAA Storm Events")
save_plot(p, "q1_events_by_hour")


# -----------------------------------------------------------------------------
# 2. Q2 Over time
# -----------------------------------------------------------------------------

by_year <- q(paste0("
  SELECT year, count(*) AS events, sum(", deaths, ") AS deaths,
         sum(", damage, ") / 1e9 AS damage_billion
  FROM storms GROUP BY 1 ORDER BY 1"))
cat("\n=== Q2: by year\n"); print(by_year, digits = 3)

# Three measures on different scales: three small panels, not two y-axes
long <- rbind(
  data.frame(year = by_year$year, measure = "Events",                       value = by_year$events),
  data.frame(year = by_year$year, measure = "Deaths",                       value = by_year$deaths),
  data.frame(year = by_year$year, measure = "Damage (billion $, nominal)",  value = by_year$damage_billion))
long$measure <- factor(long$measure, levels = unique(long$measure))

p <- ggplot(long, aes(x = year, y = value)) +
  geom_line(colour = blue, linewidth = 0.7) +
  geom_point(colour = blue, size = 1.2) +
  facet_wrap(~ measure, ncol = 1, scales = "free_y") +
  scale_y_continuous(labels = scales::comma, limits = c(0, NA)) +
  labs(title = "Events rise slowly; damage is driven by a few hurricane years",
       subtitle = "2005: Katrina, Rita, Wilma. 2017: Harvey, Irma, Maria.",
       x = NULL, y = NULL, caption = "Source: NOAA Storm Events")
save_plot(p, "q2_by_year", height = 6.5)

# The biggest single events drive the damage line
cat("\n=== Q2: the 10 most damaging single events\n")
print(q("
  SELECT begin_date, state, event_type,
         round((damage_property_usd + coalesce(damage_crops_usd, 0)) / 1e9, 1) AS damage_billion
  FROM storms WHERE damage_property_usd IS NOT NULL
  ORDER BY damage_property_usd + coalesce(damage_crops_usd, 0) DESC LIMIT 10"))


# -----------------------------------------------------------------------------
# 3. Q3 From storm to disaster
# -----------------------------------------------------------------------------
# County events only (zones have no county). An event is "declared" if a FEMA
# declaration covers its county on the day it began.

fema_by_type <- q("
  WITH ev AS (
    SELECT s.event_type, s.deaths_direct, s.damage_property_usd,
           EXISTS (SELECT 1 FROM fema f
                   WHERE f.county_fips = s.county_fips
                     AND s.begin_date BETWEEN f.incident_begin
                                          AND coalesce(f.incident_end, f.incident_begin)) AS declared
    FROM storms s WHERE s.county_fips IS NOT NULL
  )
  SELECT event_type, count(*) AS county_events,
         avg(declared::INT) AS share_declared
  FROM ev GROUP BY 1 HAVING count(*) >= 1000
  ORDER BY share_declared DESC")
cat("\n=== Q3: share of county events inside a FEMA declaration, by type (types with >= 1,000 county events)\n")
print(fema_by_type, digits = 3)

p <- ggplot(fema_by_type, aes(x = share_declared, y = reorder(event_type, share_declared))) +
  geom_col(fill = blue, width = 0.7) +
  scale_x_continuous(labels = scales::percent, limits = c(0, 1),
                     expand = expansion(mult = c(0, 0.02))) +
  labs(title = "Debris flows and floods most often fall inside a federal disaster",
       subtitle = "Hurricanes and heat are recorded by forecast zone, not county, so they are not here",
       x = "Share of county events in a county under a FEMA declaration that day", y = NULL,
       caption = "Sources: NOAA Storm Events (county events only); FEMA declarations")
save_plot(p, "q3_share_declared_by_type", height = 5)


# -----------------------------------------------------------------------------
# 4. Q4 Text
# -----------------------------------------------------------------------------

cat("\n=== Q4: narratives\n")
print(q("
  SELECT count(event_narrative) AS events_with_narrative,
         round(avg(length(event_narrative))) AS mean_characters,
         median(length(event_narrative)) AS median_characters,
         max(length(event_narrative)) AS max_characters
  FROM storms"))

narr_year <- q("
  SELECT year, avg((event_narrative IS NOT NULL)::INT) AS share_with_narrative
  FROM storms GROUP BY 1 ORDER BY 1")
p <- ggplot(narr_year, aes(x = year, y = share_with_narrative)) +
  geom_line(colour = blue, linewidth = 0.7) +
  geom_point(colour = blue, size = 1.2) +
  scale_y_continuous(labels = scales::percent, limits = c(0, 1)) +
  labs(title = "How often forecasters wrote an event narrative",
       x = NULL, y = "Events with a narrative", caption = "Source: NOAA Storm Events")
save_plot(p, "q4_narrative_share_by_year")

# Most common words in the narratives of deadly events, without filler words
stop_words <- c("the", "a", "an", "and", "of", "to", "in", "was", "were", "on", "at",
                "for", "from", "with", "by", "as", "his", "her", "he", "she", "it",
                "its", "that", "this", "is", "be", "had", "has", "after", "when",
                "into", "while", "which", "their", "they", "there", "about", "or",
                "out", "near", "also", "but", "not", "who", "one", "two", "where",
                "been", "up", "off", "over", "s", "mph", "am", "pm", "th", "st",
                # words of every report, not of what happened
                "county", "reported", "occurred", "along", "area", "across",
                "around", "several", "approximately", "miles", "located")
words_deadly <- q(paste0("
  WITH w AS (
    SELECT unnest(regexp_split_to_array(lower(event_narrative), '[^a-z]+')) AS word
    FROM storms WHERE ", deaths, " > 0 AND event_narrative IS NOT NULL
  )
  SELECT word, count(*) AS n FROM w
  WHERE length(word) > 1 AND word NOT IN ('", paste(stop_words, collapse = "','"), "')
  GROUP BY 1 ORDER BY n DESC LIMIT 25"))
cat("\n=== Q4: most common words in narratives of deadly events\n"); print(words_deadly)

p <- ggplot(words_deadly, aes(x = n, y = reorder(word, n))) +
  geom_col(fill = blue, width = 0.7) +
  scale_x_continuous(labels = scales::comma, expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Words in the reports of deadly storm events",
       x = "Times the word appears", y = NULL,
       caption = "Source: NOAA Storm Events narratives, events with at least one death")
save_plot(p, "q4_words_deadly", height = 6)


dbDisconnect(con, shutdown = TRUE)
cat("\nDone. Charts are in", out_dir, "\n")
