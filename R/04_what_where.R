# =============================================================================
# 04_what_where.R - Q1: What and where
# =============================================================================
#
# Which kinds of storms cause the most deaths, injuries and damage, and in which
# states, seasons and hours?
#
# Run from the project folder, after R/02_build_db.R. Prints the tables and
# saves the charts to output/q1/.
#
# Choices (see R/03_eda.R for why):
#   - Storm types are compared in 10 groups (table event_groups), not NOAA's 56
#     types, which include near duplicates such as 'Heat' and 'Excessive Heat'.
#   - Deaths and injuries are direct plus indirect.
#   - Damage is property plus crops, in dollars of its own year (not adjusted
#     for inflation: that is Q2). A part that was not reported counts as 0.
#   - States are joined by name, so Puerto Rico is included. Rates per person
#     use the 2020 population.
#   - Hours: only storm groups whose start time is a real time. Drought, heat
#     and winter events are mostly logged at 00:00 as all-day events.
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

out_dir <- "output/q1"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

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

deaths   <- "coalesce(deaths_direct, 0) + coalesce(deaths_indirect, 0)"
injuries <- "coalesce(injuries_direct, 0) + coalesce(injuries_indirect, 0)"
damage   <- "coalesce(damage_property_usd, 0) + coalesce(damage_crops_usd, 0)"


# -----------------------------------------------------------------------------
# 1. What: deaths, injuries and damage by storm group
# -----------------------------------------------------------------------------

by_group <- q(paste0("
  SELECT event_group, count(*) AS events,
         sum(", deaths, ")   AS deaths,
         sum(", injuries, ") AS injuries,
         sum(", damage, ") / 1e9 AS damage_billion
  FROM storms JOIN event_groups USING (event_type)
  GROUP BY 1 ORDER BY deaths DESC"))
by_group$deaths_per_1000_events <- by_group$deaths / by_group$events * 1000
cat("\n=== Storm groups, deadliest first\n")
print(by_group, digits = 3)

# The same groups on three measures; groups ordered by deaths in every panel
long <- rbind(
  data.frame(event_group = by_group$event_group, measure = "Deaths",
             value = by_group$deaths),
  data.frame(event_group = by_group$event_group, measure = "Injuries",
             value = by_group$injuries),
  data.frame(event_group = by_group$event_group, measure = "Damage (billion $)",
             value = by_group$damage_billion))
long$measure     <- factor(long$measure, levels = c("Deaths", "Injuries", "Damage (billion $)"))
long$event_group <- factor(long$event_group, levels = rev(by_group$event_group))

p <- ggplot(long, aes(x = value, y = event_group)) +
  geom_col(fill = blue, width = 0.7) +
  facet_wrap(~ measure, nrow = 1, scales = "free_x") +
  scale_x_continuous(labels = scales::comma, n.breaks = 4,
                     expand = expansion(mult = c(0, 0.08))) +
  theme(panel.spacing.x = unit(1.5, "lines")) +
  labs(title = "Heat kills the most, tornadoes injure the most, hurricanes cost the most",
       subtitle = "Storm groups, 1996-2025, ordered by deaths",
       x = NULL, y = NULL,
       caption = "Damage: property and crops, not adjusted for inflation. Source: NOAA Storm Events")
save_plot(p, "q1_groups_three_measures", width = 9, height = 4.5)

# Common vs deadly: how many events, and how deadly each one is.
# Labels go right of the point, except where neighbours would overlap.
label_pos <- data.frame(
  event_group = c("Tornado", "Coast & sea", "Fire & drought", "Thunderstorm", "Winter & cold"),
  hj = c(0.5, 0, 1, 1, 1), vj = c(-0.9, 1.6, 0.5, 0.5, 0.5))
by_group <- merge(by_group, label_pos, all.x = TRUE)
by_group$hj[is.na(by_group$hj)] <- 0
by_group$vj[is.na(by_group$vj)] <- 0.5
by_group$label <- ifelse(by_group$hj == 0, paste0("  ", by_group$event_group),
                  ifelse(by_group$hj == 1, paste0(by_group$event_group, "  "),
                         by_group$event_group))
by_group <- by_group[order(-by_group$deaths), ]

p <- ggplot(by_group, aes(x = events, y = deaths_per_1000_events)) +
  geom_point(colour = blue, size = 3) +
  geom_text(aes(label = label, hjust = hj, vjust = vj), size = 3.3, colour = "#3a3a38") +
  scale_x_log10(labels = scales::comma, expand = expansion(mult = 0.12)) +
  scale_y_log10(labels = scales::label_number(accuracy = 0.1),
                expand = expansion(mult = 0.15)) +
  labs(title = "Hurricanes and heat are rare, but the deadliest per event",
       x = "Events, 1996-2025 (log scale)",
       y = "Deaths per 1,000 events (log scale)",
       caption = "Source: NOAA Storm Events")
save_plot(p, "q1_common_vs_deadly")

# Inside the groups: the 15 deadliest NOAA event types
by_type <- q(paste0("
  SELECT event_type, event_group, count(*) AS events,
         sum(", deaths, ") AS deaths
  FROM storms JOIN event_groups USING (event_type)
  GROUP BY 1, 2 ORDER BY deaths DESC LIMIT 15"))
cat("\n=== The 15 deadliest NOAA event types\n")
print(by_type)


# -----------------------------------------------------------------------------
# 2. Where: states, per person
# -----------------------------------------------------------------------------
# For each state: deaths and damage per person, and the group that killed the
# most people there.

by_state <- q(paste0("
  WITH s AS (
    SELECT st.state_name, st.region, st.pop_2020, g.event_group,
           ", deaths, " AS deaths, ", damage, " AS damage
    FROM storms
    JOIN event_groups g USING (event_type)
    JOIN states st ON lower(trim(storms.state)) = lower(st.state_name)
  ),
  by_group AS (
    SELECT state_name, event_group, sum(deaths) AS deaths
    FROM s GROUP BY 1, 2
  ),
  top AS (
    SELECT state_name, arg_max(event_group, deaths) AS top_killer,
           max(deaths) / sum(deaths) AS top_killer_share
    FROM by_group GROUP BY 1
  )
  SELECT s.state_name, s.region, count(*) AS events,
         sum(s.deaths) AS deaths,
         sum(s.deaths) / 30.0 / s.pop_2020 * 1e6 AS deaths_per_million_per_year,
         sum(s.damage) / 30.0 / s.pop_2020       AS damage_per_person_per_year,
         top.top_killer, top.top_killer_share
  FROM s JOIN top USING (state_name)
  GROUP BY s.state_name, s.region, s.pop_2020, top.top_killer, top.top_killer_share
  ORDER BY deaths_per_million_per_year DESC"))
cat("\n=== States, highest death rate first\n")
print(by_state, digits = 3)

cat("\n=== How many states have each group as their top killer\n")
print(sort(table(by_state$top_killer), decreasing = TRUE))

# Colour shows the three groups that are the top killer in most states; the
# others are grey. Every bar is also labelled with its group, so the colour is
# never the only way to read it.
group_colours <- c("Winter & cold" = "#2a78d6",
                   "Heat"          = "#eb6834",
                   "Tornado"       = "#1baf7a",
                   "Another group" = "#b5b4ad")

top25 <- head(by_state, 25)
top25$colour_group <- ifelse(top25$top_killer %in% names(group_colours),
                             top25$top_killer, "Another group")
top25$colour_group <- factor(top25$colour_group, levels = names(group_colours))

p <- ggplot(top25, aes(x = deaths_per_million_per_year,
                       y = reorder(state_name, deaths_per_million_per_year))) +
  geom_col(aes(fill = colour_group), width = 0.75) +
  geom_text(aes(label = top_killer), hjust = -0.05, size = 2.8, colour = "#3a3a38") +
  scale_fill_manual(values = group_colours, name = "Deadliest storm group\nin the state") +
  scale_x_continuous(expand = expansion(mult = c(0, 0.3))) +
  labs(title = "Heat makes Arizona and Nevada the deadliest states per person",
       subtitle = "The 25 states with the highest storm death rate, 1996-2025",
       x = "Deaths per million residents per year (2020 population)", y = NULL,
       caption = "Sources: NOAA Storm Events; Census population estimates")
save_plot(p, "q1_states_death_rate", height = 6.5)

by_state_dmg <- by_state[order(-by_state$damage_per_person_per_year), ]
p <- ggplot(head(by_state_dmg, 20),
            aes(x = damage_per_person_per_year,
                y = reorder(state_name, damage_per_person_per_year))) +
  geom_col(fill = blue, width = 0.7) +
  scale_x_continuous(labels = scales::dollar, expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Storm damage per person is highest in Louisiana and Mississippi",
       subtitle = "The 20 states with the most damage per resident, 1996-2025",
       x = "Damage per resident per year (dollars, not adjusted for inflation)", y = NULL,
       caption = "Sources: NOAA Storm Events; Census population estimates")
save_plot(p, "q1_states_damage_per_person", height = 5.5)


# -----------------------------------------------------------------------------
# 3. When: season
# -----------------------------------------------------------------------------
# For each group, the share of its deaths in each month: each row adds to 100%,
# so a rare group and a common group are on the same scale.

by_month <- q(paste0("
  SELECT event_group, month, sum(", deaths, ") AS deaths
  FROM storms JOIN event_groups USING (event_type)
  WHERE event_group <> 'Other'
  GROUP BY 1, 2"))
by_month$share <- by_month$deaths / ave(by_month$deaths, by_month$event_group, FUN = sum)
by_month$event_group <- factor(by_month$event_group, levels = rev(by_group$event_group))

p <- ggplot(by_month, aes(x = factor(month, labels = month.abb), y = event_group, fill = share)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  scale_fill_gradient(low = "#f4f8fd", high = "#0d366b", labels = scales::percent,
                      name = "Share of the\ngroup's deaths") +
  labs(title = "Each storm group kills in its own season",
       subtitle = "Share of each group's deaths that fall in each month, 1996-2025",
       x = NULL, y = NULL, caption = "Source: NOAA Storm Events") +
  theme(panel.grid.major = element_blank())
save_plot(p, "q1_season_heatmap", width = 8, height = 4.5)

cat("\n=== Deaths by month, all groups\n")
print(q(paste0("SELECT month, count(*) AS events, sum(", deaths, ") AS deaths
                FROM storms GROUP BY 1 ORDER BY 1")))


# -----------------------------------------------------------------------------
# 4. When: hour
# -----------------------------------------------------------------------------
# Tornadoes have real start times. Are night tornadoes deadlier, when people
# are asleep and cannot see them coming?

# In 3-hour blocks: few tornadoes start in any single night hour, so one big
# outbreak would decide that hour's bar.
tornado_hour <- q(paste0("
  SELECT begin_hour // 3 * 3 AS hour, count(*) AS tornadoes,
         sum(", deaths, ") AS deaths,
         sum(", deaths, ") * 100.0 / count(*) AS deaths_per_100_tornadoes
  FROM storms WHERE event_type = 'Tornado' AND begin_hour BETWEEN 0 AND 23
  GROUP BY 1 ORDER BY 1"))
tornado_hour$block <- factor(sprintf("%d:00-%d:59", tornado_hour$hour, tornado_hour$hour + 2),
                             levels = sprintf("%d:00-%d:59", seq(0, 21, 3), seq(2, 23, 3)))
cat("\n=== Tornadoes by 3-hour block\n")
print(tornado_hour, digits = 3)

day_night <- q(paste0("
  SELECT CASE WHEN begin_hour BETWEEN 6 AND 20 THEN 'Day and evening (6:00-20:59)'
              ELSE 'Late night (21:00-5:59)' END AS time_of_day,
         count(*) AS tornadoes, sum(", deaths, ") AS deaths,
         round(sum(", deaths, ") * 100.0 / count(*), 2) AS deaths_per_100_tornadoes,
         round(avg((tor_f_scale IN ('F3','F4','F5','EF3','EF4','EF5'))::INT), 3)
           AS share_strong
  FROM storms WHERE event_type = 'Tornado'
  GROUP BY 1 ORDER BY 1"))
cat("\n=== Tornadoes by day and night\n")
print(day_night)

p <- ggplot(tornado_hour, aes(x = block, y = deaths_per_100_tornadoes)) +
  geom_col(fill = blue, width = 0.75) +
  geom_text(aes(label = paste0(scales::comma(tornadoes), "\ntornadoes")),
            vjust = -0.3, size = 2.7, colour = "#6b6b66", lineheight = 0.9) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.2))) +
  labs(title = "Late-night tornadoes kill almost twice as many people per tornado",
       subtitle = "Deaths per 100 tornadoes, by when the tornado began (local time), 1996-2025",
       x = NULL, y = "Deaths per 100 tornadoes",
       caption = "Source: NOAA Storm Events")
save_plot(p, "q1_tornado_deaths_by_hour")


dbDisconnect(con, shutdown = TRUE)
cat("\nDone. Charts are in", out_dir, "\n")
