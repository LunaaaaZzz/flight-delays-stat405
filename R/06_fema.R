# =============================================================================
# 06_fema.R - Q3: From storm to disaster
# =============================================================================
#
# Which storms lead to a federal (FEMA) disaster declaration? How do declared
# and undeclared storms differ in deaths and damage, and does that differ by
# region?
#
# Run from the project folder, after R/02_build_db.R. Prints the tables and
# saves the charts to output/q3/.
#
# How a storm event is linked to a declaration ("declared"):
#   - Declarations: major disasters (DR) and emergencies (EM). Fire management
#     grants (FM) are left out: they pay to fight a fire, not for a disaster.
#   - The declaration must be of a matching kind: a tornado matches 'Tornado'
#     or 'Severe Storm', not 'Biological' (COVID-19 put every county under a
#     declaration in 2020) or 'Earthquake'. The table `kinds` below lists the
#     matches. FEMA has no kind for heat or fog, so those are never declared.
#   - Place: the same county for county events. Zone events (hurricanes, heat,
#     winter, wind) have no county, so for them the same state is enough. This
#     is looser, so their share is an upper bound.
#   - Time: the event began between the incident's first and last day.
#   - Damage in 2025 dollars; deaths direct plus indirect.
#   - "Harmful" events: at least one death or $1 million damage. Most events
#     (a hail report, a gust of wind) could never be a disaster on their own.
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

out_dir <- "output/q3"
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


# -----------------------------------------------------------------------------
# 1. Link each storm event to a matching declaration
# -----------------------------------------------------------------------------
# Which FEMA incident types count as a match for each storm group. Floods also
# match 'Fire': mudslides after a wildfire are declared under the fire
# (e.g. Montecito, California, 2018).

kinds <- list(
  "Flood"                = c("Flood", "Severe Storm", "Hurricane", "Tropical Storm",
                             "Typhoon", "Coastal Storm", "Mud/Landslide", "Fire"),
  "Tornado"              = c("Tornado", "Severe Storm"),
  "Thunderstorm"         = c("Severe Storm", "Straight-Line Winds", "Tornado"),
  "Hurricane & tropical" = c("Hurricane", "Tropical Storm", "Typhoon", "Tropical Depression",
                             "Coastal Storm", "Severe Storm", "Flood"),
  "Winter & cold"        = c("Snowstorm", "Severe Ice Storm", "Winter Storm", "Freezing",
                             "Severe Storm"),
  "Wind"                 = c("Severe Storm", "Straight-Line Winds", "Hurricane",
                             "Coastal Storm", "Snowstorm", "Winter Storm", "Typhoon"),
  "Coast & sea"          = c("Coastal Storm", "Hurricane", "Tropical Storm", "Typhoon",
                             "Severe Storm", "Flood", "Tsunami"),
  "Fire & drought"       = c("Fire", "Drought")
)
duckdb::duckdb_register(con, "kinds", data.frame(
  event_group   = rep(names(kinds), lengths(kinds)),
  incident_type = unlist(kinds, use.names = FALSE)))

# One row per storm event that finds its state, with a declared flag.
# Kept in R (about 1.7 million rows) for the tables and the model below.
events <- q("
  WITH ev AS (
    SELECT s.event_id, g.event_group, st.state_name, st.region, s.year,
           s.county_fips, st.state_fips, s.begin_date,
           coalesce(s.deaths_direct, 0) + coalesce(s.deaths_indirect, 0) AS deaths,
           (coalesce(s.damage_property_usd, 0) + coalesce(s.damage_crops_usd, 0)) * c.to_2025
             AS damage
    FROM storms s
    JOIN event_groups g USING (event_type)
    JOIN cpi c USING (year)
    JOIN states st ON lower(trim(s.state)) = lower(st.state_name)
  ),
  declared AS (
    SELECT DISTINCT ev.event_id
    FROM ev
    JOIN kinds k USING (event_group)
    JOIN fema f
      ON f.incident_type = k.incident_type
     AND f.declaration_type IN ('DR', 'EM')
     AND f.state_fips = ev.state_fips
     AND ev.begin_date BETWEEN f.incident_begin AND coalesce(f.incident_end, f.incident_begin)
     AND (f.county_fips = ev.county_fips      -- same county
          OR f.county_fips IS NULL            -- the declaration covers the whole state
          OR ev.county_fips IS NULL)          -- zone event: same state is enough
  )
  SELECT ev.event_id, ev.event_group, ev.state_name, ev.region, ev.year,
         ev.county_fips IS NOT NULL AS county_event, ev.deaths, ev.damage,
         d.event_id IS NOT NULL AS declared
  FROM ev LEFT JOIN declared d USING (event_id)")

events$harmful <- events$deaths > 0 | events$damage >= 1e6
cat("\n=== Storm events linked to a state:", format(nrow(events), big.mark = ","), "\n")
cat("Share declared, all events:     ", round(mean(events$declared), 3), "\n")
cat("Share declared, harmful events: ", round(mean(events$declared[events$harmful]), 3), "\n")
cat("Share of all deaths in declared events: ",
    round(sum(events$deaths[events$declared]) / sum(events$deaths), 3), "\n")
cat("Share of all damage in declared events: ",
    round(sum(events$damage[events$declared]) / sum(events$damage), 3), "\n")


# -----------------------------------------------------------------------------
# 2. Which storm groups become disasters
# -----------------------------------------------------------------------------

by_group <- do.call(rbind, lapply(split(events, events$event_group), function(d) data.frame(
  event_group     = d$event_group[1],
  events          = nrow(d),
  harmful_events  = sum(d$harmful),
  share_harmful_declared = mean(d$declared[d$harmful]),
  deaths          = sum(d$deaths),
  share_deaths_declared  = sum(d$deaths[d$declared]) / sum(d$deaths),
  damage_billion  = sum(d$damage) / 1e9,
  share_damage_declared  = sum(d$damage[d$declared]) / sum(d$damage))))
by_group <- by_group[order(-by_group$deaths), ]
cat("\n=== Storm groups: how much falls under a federal declaration\n")
print(by_group, digits = 3, row.names = FALSE)

# Share of each group's deaths and damage that fall under a declaration.
# 'Other' (fog, volcanic ash) is left out: tiny, and never declared.
long <- rbind(
  data.frame(event_group = by_group$event_group, measure = "Share of deaths",
             value = by_group$share_deaths_declared),
  data.frame(event_group = by_group$event_group, measure = "Share of damage",
             value = by_group$share_damage_declared))
long <- subset(long, event_group != "Other")
long$value[is.na(long$value)] <- 0
long$measure     <- factor(long$measure, levels = c("Share of deaths", "Share of damage"))
long$event_group <- factor(long$event_group, levels = rev(by_group$event_group))

p <- ggplot(long, aes(x = value, y = event_group)) +
  geom_col(fill = blue, width = 0.7) +
  geom_text(aes(label = scales::percent(value, accuracy = 1)),
            hjust = -0.15, size = 2.9, colour = ink) +
  facet_wrap(~ measure, nrow = 1) +
  scale_x_continuous(labels = scales::percent, limits = c(0, 1.12), breaks = c(0, 0.5, 1),
                     expand = expansion(mult = c(0, 0))) +
  theme(panel.spacing.x = unit(1.5, "lines")) +
  labs(title = "Heat kills the most people, but is never a federal disaster",
       subtitle = paste0("Share of each storm group's deaths and damage that fell under a ",
                         "FEMA declaration, 1996-2025.\nGroups ordered by deaths."),
       x = NULL, y = NULL,
       caption = "Sources: NOAA Storm Events; FEMA disaster declarations")
save_plot(p, "q3_declared_by_group", width = 8.5, height = 4.5)


# -----------------------------------------------------------------------------
# 3. Declared vs not: how big are they?
# -----------------------------------------------------------------------------
# The chance of a declaration rises with damage and with deaths.

damage_breaks <- c(-Inf, 0, 1e5, 1e6, 1e7, 1e8, Inf)
damage_labels <- c("None\nreported", "Under\n$100k", "$100k-\n$1M", "$1M-\n$10M",
                   "$10M-\n$100M", "$100M\nor more")
events$damage_band <- cut(events$damage, damage_breaks, labels = damage_labels)
events$death_band  <- cut(events$deaths, c(-Inf, 0, 1, 4, Inf),
                          labels = c("No deaths", "1 death", "2-4 deaths", "5 or more"))

by_damage <- aggregate(cbind(events = 1, declared) ~ damage_band, events, sum)
by_damage$share <- by_damage$declared / by_damage$events
by_deaths <- aggregate(cbind(events = 1, declared) ~ death_band, events, sum)
by_deaths$share <- by_deaths$declared / by_deaths$events
cat("\n=== Share declared, by damage (2025 dollars)\n"); print(by_damage, digits = 3)
cat("\n=== Share declared, by deaths\n");                print(by_deaths, digits = 3)

size <- rbind(
  data.frame(band = as.character(by_damage$damage_band), share = by_damage$share,
             events = by_damage$events, measure = "By damage (2025 dollars)"),
  data.frame(band = as.character(by_deaths$death_band), share = by_deaths$share,
             events = by_deaths$events, measure = "By deaths"))
size$band    <- factor(size$band, levels = c(damage_labels, levels(events$death_band)))
size$measure <- factor(size$measure, levels = c("By damage (2025 dollars)", "By deaths"))

p <- ggplot(size, aes(x = band, y = share)) +
  geom_col(fill = blue, width = 0.7) +
  geom_text(aes(label = scales::percent(share, accuracy = 1)),
            vjust = -0.4, size = 2.9, colour = ink) +
  facet_grid(~ measure, scales = "free_x", space = "free_x") +
  scale_y_continuous(labels = scales::percent, limits = c(0, 1),
                     expand = expansion(mult = c(0, 0.02))) +
  theme(panel.spacing.x = unit(2, "lines"), panel.grid.major.x = element_blank()) +
  labs(title = "The bigger the storm, the more likely a federal declaration",
       subtitle = "Share of storm events that fell under a FEMA declaration, 1996-2025",
       x = NULL, y = NULL,
       caption = "Sources: NOAA Storm Events; FEMA disaster declarations")
save_plot(p, "q3_declared_by_size", width = 9, height = 4.2)


# -----------------------------------------------------------------------------
# 4. Region
# -----------------------------------------------------------------------------
# Among harmful events, does the share declared differ by Census region?
# Puerto Rico has no region and is left out here.

harm <- subset(events, harmful & !is.na(region))
harm$damage_size <- cut(harm$damage, c(-Inf, 1e6, 1e7, Inf),
                        labels = c("Deaths, under $1M damage", "$1M-$10M damage",
                                   "$10M or more damage"))
by_region <- aggregate(cbind(events = 1, declared) ~ region + damage_size, harm, sum)
by_region$share <- by_region$declared / by_region$events
cat("\n=== Harmful events: share declared by region and damage\n")
print(by_region[order(by_region$damage_size, by_region$region), ], digits = 3, row.names = FALSE)

p <- ggplot(by_region, aes(x = share, y = factor(region, levels = rev(sort(unique(region)))))) +
  geom_col(fill = blue, width = 0.7) +
  geom_text(aes(label = scales::percent(share, accuracy = 1)),
            hjust = -0.15, size = 2.9, colour = ink) +
  facet_wrap(~ damage_size, nrow = 1) +
  scale_x_continuous(labels = scales::percent, limits = c(0, 1.1), breaks = c(0, 0.5, 1),
                     expand = expansion(mult = c(0, 0))) +
  theme(panel.spacing.x = unit(1.5, "lines")) +
  labs(title = "For the same damage, Northeast storms are declared most often",
       subtitle = "Share of harmful storm events (a death or $1M+ damage) under a FEMA declaration",
       x = NULL, y = NULL,
       caption = "Sources: NOAA Storm Events; FEMA disaster declarations; Census regions")
save_plot(p, "q3_declared_by_region", width = 9, height = 3.6)

# Logistic regression on harmful events: the effect of each factor on the odds
# of a declaration, holding the others fixed. Heat and Other are left out
# (never declared, so their odds are zero). Reference levels: Flood, South.
harm_model <- subset(harm, !event_group %in% c("Heat", "Other"))
harm_model$event_group <- relevel(factor(harm_model$event_group), ref = "Flood")
harm_model$region      <- relevel(factor(harm_model$region), ref = "South")
harm_model$log10_damage <- log10(harm_model$damage + 1)
harm_model$any_death    <- harm_model$deaths > 0
harm_model$decade       <- (harm_model$year - 1996) / 10

fit <- glm(declared ~ log10_damage + any_death + event_group + region + decade,
           family = binomial, data = harm_model)
ci <- confint.default(fit)
odds <- data.frame(odds_ratio = exp(coef(fit)), low = exp(ci[, 1]), high = exp(ci[, 2]),
                   p = coef(summary(fit))[, 4])
cat("\n=== Logistic regression: odds of a declaration (harmful events, n =",
    format(nrow(harm_model), big.mark = ","), ")\n")
cat("Odds ratio > 1: more likely to be declared. Reference: Flood, South.\n")
print(round(odds[-1, ], 3))


# -----------------------------------------------------------------------------
# 5. The biggest undeclared storms
# -----------------------------------------------------------------------------

cat("\n=== The 10 deadliest undeclared events\n")
top_undeclared <- subset(events, !declared)
top_undeclared <- top_undeclared[order(-top_undeclared$deaths), ][1:10, ]
print(top_undeclared[, c("year", "state_name", "event_group", "deaths", "damage")],
      row.names = FALSE)

cat("\n=== The 10 deadliest undeclared events, not heat\n")
top_undeclared <- subset(events, !declared & event_group != "Heat")
top_undeclared <- top_undeclared[order(-top_undeclared$deaths), ][1:10, ]
print(top_undeclared[, c("year", "state_name", "event_group", "deaths", "damage")],
      row.names = FALSE)


dbDisconnect(con, shutdown = TRUE)
cat("\nDone. Charts are in", out_dir, "\n")
