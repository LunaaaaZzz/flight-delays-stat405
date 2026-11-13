# =============================================================================
# 05_trends.R - Q2: Over time
# =============================================================================
#
# Have storms become more frequent, deadlier or more damaging from 1996 to 2025?
#
# Run from the project folder, after R/02_build_db.R. Prints the tables and
# saves the charts to output/q2/.
#
# Choices:
#   - Damage is converted to 2025 dollars with the consumer price index
#     (table cpi): damage * to_2025. A part that was not reported counts as 0.
#   - Deaths and injuries are direct plus indirect.
#   - Reporting changed over time (more spotters, better radar), so a rise in
#     the number of events is not the same as more storms. We compare all
#     events with strong (F3/EF3 and up) tornadoes, which were always reported.
#   - Trends are tested with a regression on year: quasi-Poisson for yearly
#     counts (deaths), a linear model on log damage. 30 points, so the tests
#     are rough; we read them together with the charts.
#   - NOAA fills in damage for the latest storms late (2024 Hurricane Helene
#     shows only part of its damage, 2025 almost none), so the last two years
#     of damage are too low.
#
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

out_dir <- "output/q2"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

blue <- "#2a78d6"
grey <- "#b5b4ad"
ink  <- "#3a3a38"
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

deaths    <- "coalesce(deaths_direct, 0) + coalesce(deaths_indirect, 0)"
damage    <- "coalesce(damage_property_usd, 0) + coalesce(damage_crops_usd, 0)"
damage_25 <- paste0("(", damage, ") * to_2025")
strong    <- "tor_f_scale IN ('F3', 'F4', 'F5', 'EF3', 'EF4', 'EF5')"

# Percent change per year from a regression on year, with a 95% interval
pct_per_year <- function(fit) {
  b  <- coef(summary(fit))["year", ]
  ci <- b[1] + c(-1.96, 1.96) * b[2]
  sprintf("%+.1f%% per year (95%% CI %+.1f%% to %+.1f%%, p = %.3f)",
          100 * (exp(b[1]) - 1), 100 * (exp(ci[1]) - 1), 100 * (exp(ci[2]) - 1), b[4])
}


# -----------------------------------------------------------------------------
# 1. Inflation: how much it changes the totals
# -----------------------------------------------------------------------------

cat("\n=== Consumer price index: what $1 of each year is worth in 2025 dollars\n")
print(q("SELECT year, cpi, round(to_2025, 2) AS to_2025 FROM cpi
         WHERE year IN (1996, 2000, 2005, 2010, 2015, 2020, 2025) ORDER BY year"))

cat("\n=== Total damage 1996-2025, billion dollars\n")
print(q(paste0("
  SELECT round(sum(", damage, ") / 1e9)    AS as_recorded,
         round(sum(", damage_25, ") / 1e9) AS in_2025_dollars
  FROM storms JOIN cpi USING (year)")))


# -----------------------------------------------------------------------------
# 2. Each year: events, deaths, damage
# -----------------------------------------------------------------------------

by_year <- q(paste0("
  SELECT year, count(*) AS events,
         count(*) FILTER (WHERE event_type = 'Tornado' AND ", strong, ") AS strong_tornadoes,
         sum(", deaths, ") AS deaths,
         sum(", deaths, ") FILTER (WHERE event_group <> 'Heat') AS deaths_without_heat,
         sum(", damage_25, ") / 1e9 AS damage_billion_2025,
         sum(", damage_25, ") FILTER (WHERE event_group = 'Hurricane & tropical') / 1e9
           AS hurricane_damage_billion_2025
  FROM storms JOIN cpi USING (year) JOIN event_groups USING (event_type)
  GROUP BY 1 ORDER BY 1"))
cat("\n=== Each year\n")
print(by_year, digits = 3)

# Episodes (whole storm systems) with $1 billion or more damage in 2025 dollars.
# Big damage is reported in every year, so this count is less affected by
# changes in reporting than the count of all events.
billion <- q(paste0("
  WITH e AS (
    SELECT episode_id, min(year) AS year, sum(", damage_25, ") AS damage
    FROM storms JOIN cpi USING (year) GROUP BY 1
  )
  SELECT year, count(*) FILTER (WHERE damage >= 1e9) AS billion_dollar_storms
  FROM e GROUP BY 1 ORDER BY 1"))
by_year <- merge(by_year, billion)

cat("\n=== Trends, 1996-2025\n")
cat("Events:           ", pct_per_year(glm(events ~ year, quasipoisson, by_year)), "\n")
cat("Strong tornadoes: ", pct_per_year(glm(strong_tornadoes ~ year, quasipoisson, by_year)), "\n")
cat("Deaths:           ", pct_per_year(glm(deaths ~ year, quasipoisson, by_year)), "\n")
cat("Deaths, no heat:  ", pct_per_year(glm(deaths_without_heat ~ year, quasipoisson, by_year)), "\n")
cat("$1B storms:       ", pct_per_year(glm(billion_dollar_storms ~ year, quasipoisson, by_year)), "\n")
cat("Damage (log), 1996-2023:",
    pct_per_year(lm(log(damage_billion_2025) ~ year, subset(by_year, year <= 2023))), "\n")

# Small multiples, one measure per panel (no second axis). The grey line is
# the straight-line trend.
long <- rbind(
  data.frame(year = by_year$year, value = by_year$events,
             measure = "Events reported"),
  data.frame(year = by_year$year, value = by_year$strong_tornadoes,
             measure = "Strong tornadoes (F3/EF3 and up)"),
  data.frame(year = by_year$year, value = by_year$deaths,
             measure = "Deaths"))
long$measure <- factor(long$measure, levels = unique(long$measure))

p <- ggplot(long, aes(x = year, y = value)) +
  geom_smooth(method = "lm", formula = y ~ x, se = FALSE,
              colour = grey, linewidth = 0.6, linetype = "dashed") +
  geom_line(colour = blue, linewidth = 0.7) +
  geom_point(colour = blue, size = 1.3) +
  facet_wrap(~ measure, nrow = 1, scales = "free_y") +
  scale_y_continuous(labels = scales::comma, limits = c(0, NA),
                     expand = expansion(mult = c(0, 0.08))) +
  theme(panel.spacing.x = unit(1.5, "lines")) +
  labs(title = "More storms are reported each year, but not more strong tornadoes",
       subtitle = "Each year, 1996-2025. Dashed line: straight-line trend",
       x = NULL, y = NULL, caption = "Source: NOAA Storm Events")
save_plot(p, "q2_events_tornadoes_deaths", width = 9, height = 3.8)


# -----------------------------------------------------------------------------
# 3. Damage in 2025 dollars
# -----------------------------------------------------------------------------
# Hurricanes in blue, all other storms in grey, stacked.

dmg <- rbind(
  data.frame(year = by_year$year, part = "Hurricanes & tropical storms",
             value = by_year$hurricane_damage_billion_2025),
  data.frame(year = by_year$year, part = "All other storms",
             value = by_year$damage_billion_2025 - by_year$hurricane_damage_billion_2025))
dmg$part <- factor(dmg$part, levels = c("All other storms", "Hurricanes & tropical storms"))

notes <- data.frame(year  = c(2005, 2012, 2017),
                    value = by_year$damage_billion_2025[match(c(2005, 2012, 2017), by_year$year)],
                    label = c("Katrina, Rita\nand Wilma", "Sandy", "Harvey, Irma\nand Maria"))

p <- ggplot(dmg, aes(x = year, y = value)) +
  geom_col(aes(fill = part), width = 0.8) +
  geom_text(data = notes, aes(label = label), vjust = -0.3, size = 2.8,
            colour = ink, lineheight = 0.9) +
  annotate("text", x = 2025.4, y = 32, label = "2024-2025 damage\nnot yet complete",
           size = 2.8, colour = "#6b6b66", lineheight = 0.9, hjust = 1) +
  scale_fill_manual(values = c("All other storms" = grey,
                               "Hurricanes & tropical storms" = blue), name = NULL) +
  scale_y_continuous(labels = scales::dollar, expand = expansion(mult = c(0, 0.12))) +
  theme(legend.position = "top", legend.justification = "left") +
  labs(title = "Damage jumps in a few hurricane years, with no steady rise",
       subtitle = "Storm damage each year, billion dollars, adjusted to 2025 dollars",
       x = NULL, y = NULL,
       caption = paste0("Damage: property and crops. Hurricane flooding is often recorded as a flood ",
                        "(Harvey, 2017), so part of it is grey.\n",
                        "Sources: NOAA Storm Events; BLS consumer price index"))
save_plot(p, "q2_damage_by_year")


# -----------------------------------------------------------------------------
# 4. Which groups changed: first ten years vs last ten years
# -----------------------------------------------------------------------------

by_period <- q(paste0("
  SELECT event_group,
         sum(", deaths, ") FILTER (WHERE year <= 2005) / 10.0 AS deaths_1996_2005,
         sum(", deaths, ") FILTER (WHERE year >= 2016) / 10.0 AS deaths_2016_2025,
         count(*) FILTER (WHERE year <= 2005) / 10.0 AS events_1996_2005,
         count(*) FILTER (WHERE year >= 2016) / 10.0 AS events_2016_2025
  FROM storms JOIN event_groups USING (event_type)
  GROUP BY 1 ORDER BY deaths_2016_2025 DESC"))
by_period$change <- by_period$deaths_2016_2025 - by_period$deaths_1996_2005
cat("\n=== Deaths and events per year: 1996-2005 vs 2016-2025\n")
print(by_period, digits = 3)

# Dumbbell: grey dot = first ten years, blue dot = last ten years
by_period$event_group <- factor(by_period$event_group,
                                levels = by_period$event_group[order(by_period$deaths_2016_2025)])
p <- ggplot(by_period, aes(y = event_group)) +
  geom_segment(aes(x = deaths_1996_2005, xend = deaths_2016_2025, yend = event_group),
               colour = "#d6d5ce", linewidth = 1.6) +
  geom_point(aes(x = deaths_1996_2005, colour = "1996-2005"), size = 3) +
  geom_point(aes(x = deaths_2016_2025, colour = "2016-2025"), size = 3) +
  scale_colour_manual(values = c("1996-2005" = grey, "2016-2025" = blue), name = NULL) +
  scale_x_continuous(limits = c(0, NA), expand = expansion(mult = c(0, 0.05))) +
  theme(legend.position = "top", legend.justification = "left",
        panel.grid.major.y = element_blank()) +
  labs(title = "Heat deaths almost tripled; most other groups changed little",
       subtitle = "Average deaths per year, first ten years vs last ten years",
       x = "Deaths per year", y = NULL, caption = "Source: NOAA Storm Events")
save_plot(p, "q2_deaths_by_group_then_now", height = 4.5)


# -----------------------------------------------------------------------------
# 5. Heat: where the rise comes from
# -----------------------------------------------------------------------------

heat_states <- q(paste0("
  SELECT state,
         sum(", deaths, ") FILTER (WHERE year <= 2005) AS deaths_1996_2005,
         sum(", deaths, ") FILTER (WHERE year >= 2016) AS deaths_2016_2025
  FROM storms JOIN event_groups USING (event_type)
  WHERE event_group = 'Heat'
  GROUP BY 1 ORDER BY deaths_2016_2025 DESC LIMIT 10"))
cat("\n=== Heat deaths by state, the 10 states with the most in 2016-2025\n")
print(heat_states)

heat_year <- q(paste0("
  SELECT year,
         CASE WHEN state IN ('ARIZONA', 'NEVADA') THEN 'Arizona and Nevada'
              ELSE 'All other states' END AS area,
         sum(", deaths, ") AS deaths
  FROM storms JOIN event_groups USING (event_type)
  WHERE event_group = 'Heat'
  GROUP BY 1, 2 ORDER BY 1, 2"))
# A year with no heat deaths in an area has no row: fill it in as 0
heat_year <- merge(expand.grid(year = 1996:2025,
                               area = c("All other states", "Arizona and Nevada")),
                   heat_year, all.x = TRUE)
heat_year$deaths[is.na(heat_year$deaths)] <- 0
heat_year$area <- factor(heat_year$area, levels = c("All other states", "Arizona and Nevada"))

cat("\nHeat deaths, Arizona and Nevada:",
    pct_per_year(glm(deaths ~ year, quasipoisson,
                     subset(heat_year, area == "Arizona and Nevada"))), "\n")
cat("Heat deaths, all other states:  ",
    pct_per_year(glm(deaths ~ year, quasipoisson,
                     subset(heat_year, area == "All other states"))), "\n")

# Two series, so each line is labelled at its end
ends <- subset(heat_year, year == 2025)
p <- ggplot(heat_year, aes(x = year, y = deaths, colour = area)) +
  geom_line(linewidth = 0.8) +
  geom_point(size = 1.4) +
  geom_text(data = ends, aes(label = area), hjust = -0.08, size = 3.2, colour = ink) +
  scale_colour_manual(values = c("All other states" = grey, "Arizona and Nevada" = blue),
                      name = NULL) +
  scale_x_continuous(limits = c(1996, 2031), breaks = seq(2000, 2025, 5)) +
  scale_y_continuous(limits = c(0, NA), expand = expansion(mult = c(0, 0.05))) +
  theme(legend.position = "none") +
  labs(title = "The rise in heat deaths comes mostly from Arizona and Nevada",
       subtitle = "Heat deaths each year, 1996-2025",
       x = NULL, y = "Deaths",
       caption = "Source: NOAA Storm Events")
save_plot(p, "q2_heat_deaths_by_year")


dbDisconnect(con, shutdown = TRUE)
cat("\nDone. Charts are in", out_dir, "\n")
