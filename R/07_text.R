# =============================================================================
# 07_text.R - Q4: What the storm narratives tell us
# =============================================================================
#
# What do the written storm reports tell us that the coded columns do not:
# how people died, what makes a storm deadly, and where the death counts
# come from?
#
# Run from the project folder, after R/02_build_db.R. Prints the tables and
# saves the charts to output/q4/.
#
# Method: keyword patterns (regular expressions) on the event narrative, and
# word counts. Only events that have a narrative are used: 61% of all events,
# and about 3 in 4 deadly events.
#
# Note on patterns: DuckDB's regular expressions here do not support \b, so a
# whole word is written as (^|[^a-z])word([^a-z]|$), made by whole_word().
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

out_dir <- "output/q4"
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

deaths <- "coalesce(deaths_direct, 0) + coalesce(deaths_indirect, 0)"
whole_word <- function(words) paste0("(^|[^a-z])(", paste(words, collapse = "|"), ")([^a-z]|$)")


# -----------------------------------------------------------------------------
# 1. How much text is there
# -----------------------------------------------------------------------------

cat("\n=== Narratives\n")
print(q(paste0("
  SELECT count(*) AS events, count(event_narrative) AS with_narrative,
         count(*) FILTER (WHERE ", deaths, " > 0) AS deadly_events,
         count(event_narrative) FILTER (WHERE ", deaths, " > 0) AS deadly_with_narrative,
         median(length(event_narrative)) AS median_characters
  FROM storms")))


# -----------------------------------------------------------------------------
# 2. How people died
# -----------------------------------------------------------------------------
# For each storm group, the share of deadly events whose narrative mentions
# each circumstance. One narrative can mention several.

circumstances <- c(
  "In a vehicle"            = whole_word(c("vehicles?", "cars?", "trucks?", "suv", "vans?",
                                           "drove", "driving", "drivers?", "motorists?")),
  "In a mobile home"        = "mobile home|manufactured home|trailer",
  "In the water"            = paste0("swimm|rip current|drown|", whole_word(c("surf", "beach",
                                     "boats?", "boating", "kayak[a-z]*", "fishing"))),
  "Hit by a falling tree"   = "tree fell|tree that fell|falling tree|fallen tree|tree limb|struck by a tree|tree on",
  "Found outdoors"          = whole_word(c("outside", "outdoors", "yard", "hiking", "hikers?",
                                           "walking", "homeless"))
)

circ_sql <- paste0("avg(regexp_matches(lower(event_narrative), '", circumstances, "')::INT) AS \"",
                   names(circumstances), "\"", collapse = ",\n         ")
how_died <- q(paste0("
  SELECT event_group, count(*) AS deadly_events_with_text,
         ", circ_sql, "
  FROM storms JOIN event_groups USING (event_type)
  WHERE ", deaths, " > 0 AND event_narrative IS NOT NULL
  GROUP BY 1 ORDER BY sum(", deaths, ") DESC"))
cat("\n=== Share of deadly events whose narrative mentions each circumstance\n")
print(how_died, digits = 2, row.names = FALSE)

long <- data.frame(
  event_group  = rep(how_died$event_group, length(circumstances)),
  circumstance = rep(names(circumstances), each = nrow(how_died)),
  share        = unlist(how_died[names(circumstances)], use.names = FALSE))
long$event_group  <- factor(long$event_group, levels = rev(how_died$event_group))
long$circumstance <- factor(long$circumstance, levels = names(circumstances))

p <- ggplot(long, aes(x = circumstance, y = event_group, fill = share)) +
  geom_tile(colour = "white", linewidth = 0.8) +
  geom_text(aes(label = scales::percent(share, accuracy = 1),
                colour = share > 0.45), size = 3) +
  scale_colour_manual(values = c("FALSE" = ink, "TRUE" = "white"), guide = "none") +
  scale_fill_gradient(low = "#f4f8fd", high = "#0d366b", labels = scales::percent,
                      limits = c(0, 1), name = "Share of\ndeadly events") +
  scale_x_discrete(position = "top") +
  theme(panel.grid.major = element_blank()) +
  labs(title = "Floods kill in cars, tornadoes in mobile homes",
       subtitle = paste0("Share of deadly storm events whose written report mentions each ",
                         "circumstance, 1996-2025.\nGroups ordered by deaths."),
       x = NULL, y = NULL,
       caption = "Source: NOAA Storm Events narratives (deadly events with a narrative)")
save_plot(p, "q4_how_people_died", width = 8.5, height = 5)


# -----------------------------------------------------------------------------
# 3. Tornadoes and mobile homes, for the same tornado strength
# -----------------------------------------------------------------------------
# Stronger tornadoes kill more, so compare tornadoes of the same rating:
# among tornadoes whose report says homes were hit, how often did someone die
# when the report mentions a mobile home, and when it does not?

mobile <- q(paste0("
  SELECT CASE WHEN tor_f_scale IN ('F0', 'F1', 'EF0', 'EF1') THEN 'EF0-EF1'
              WHEN tor_f_scale IN ('F2', 'EF2') THEN 'EF2'
              ELSE 'EF3-EF5' END AS strength,
         regexp_matches(lower(event_narrative), '", circumstances[["In a mobile home"]], "')
           AS mobile_home,
         count(*) AS tornadoes,
         avg((", deaths, " > 0)::INT) AS share_deadly
  FROM storms
  WHERE event_type = 'Tornado'
    AND tor_f_scale IN ('F0','F1','F2','F3','F4','F5','EF0','EF1','EF2','EF3','EF4','EF5')
    AND regexp_matches(lower(event_narrative), 'home|house|residence|trailer')
  GROUP BY 1, 2 ORDER BY 1, 2"))
mobile$home <- ifelse(mobile$mobile_home, "Report mentions a mobile home", "Other homes only")
cat("\n=== Tornadoes that hit homes: share deadly, by strength and mobile home\n")
print(mobile, digits = 3, row.names = FALSE)

p <- ggplot(mobile, aes(x = strength, y = share_deadly, fill = home)) +
  geom_col(position = position_dodge(width = 0.8), width = 0.75) +
  geom_text(aes(label = scales::percent(share_deadly, accuracy = 0.1)),
            position = position_dodge(width = 0.8), vjust = -0.4, size = 3, colour = ink) +
  scale_fill_manual(values = c("Report mentions a mobile home" = blue,
                               "Other homes only" = grey), name = NULL) +
  scale_y_continuous(labels = scales::percent, expand = expansion(mult = c(0, 0.12))) +
  theme(legend.position = "top", legend.justification = "left",
        panel.grid.major.x = element_blank()) +
  labs(title = "For the same strength, tornadoes that hit mobile homes kill more often",
       subtitle = "Share of tornadoes that killed someone, among tornadoes whose report says homes were hit",
       x = "Tornado strength (Enhanced Fujita scale)", y = NULL,
       caption = "Source: NOAA Storm Events narratives, 1996-2025")
save_plot(p, "q4_tornado_mobile_homes")


# -----------------------------------------------------------------------------
# 4. Which words mark deadly events
# -----------------------------------------------------------------------------
# For each word: the share of deadly narratives that use it vs the share of
# other narratives that use it. Words that only say someone died ('killed',
# 'fatality') are left out, so what is left is the situation.
# Only words used in at least 100 deadly narratives.

stop_death <- c("died", "dies", "death", "deaths", "dead", "killed", "killing", "fatal",
                "fatality", "fatalities", "fatally", "body", "bodies", "drowned", "drowning",
                "deceased", "victim", "victims", "medical", "examiner", "coroner",
                "indirect", "direct", "pronounced", "succumbed", "perished", "remains",
                "recovered", "found", "missing", "injured", "injuries", "injury", "hospital",
                "transported", "old", "year", "man", "woman", "male", "female", "his", "her",
                "he", "she", "him", "person", "people", "persons", "individual", "individuals",
                # people and family
                "men", "women", "boy", "boys", "girl", "girls", "child", "children", "son",
                "daughter", "father", "mother", "wife", "husband", "family", "teen", "teenager",
                "unfortunately",
                # the standard wording of health department heat reports (see section 5)
                "gender", "age", "circumstances", "unavailable", "details", "health",
                "maricopa", "department", "public", "causes", "cause", "factor", "contributing",
                "primary", "heatrisk", "risk", "pima", "exact", "associated", "related",
                "confirmed", "who", "such", "adult")

words <- q(paste0("
  WITH docs AS (
    SELECT (", deaths, " > 0) AS deadly,
           list_distinct(regexp_split_to_array(lower(event_narrative), '[^a-z]+')) AS ws
    FROM storms WHERE event_narrative IS NOT NULL
  ),
  totals AS (SELECT deadly, count(*) AS n_docs FROM docs GROUP BY 1),
  w AS (
    SELECT deadly, unnest(ws) AS word FROM docs
  )
  SELECT word,
         count(*) FILTER (WHERE deadly)     AS deadly_docs,
         count(*) FILTER (WHERE NOT deadly) AS other_docs,
         (SELECT n_docs FROM totals WHERE deadly)     AS n_deadly,
         (SELECT n_docs FROM totals WHERE NOT deadly) AS n_other
  FROM w
  WHERE length(word) > 2
    AND word NOT IN ('", paste(stop_death, collapse = "','"), "')
  GROUP BY 1
  HAVING count(*) FILTER (WHERE deadly) >= 100"))
words$share_deadly <- words$deadly_docs / words$n_deadly
words$share_other  <- (words$other_docs + 1) / (words$n_other + 1)
words$times_more   <- words$share_deadly / words$share_other
words <- words[order(-words$times_more), ]
cat("\n=== Words most typical of deadly narratives\n")
print(head(words[, c("word", "deadly_docs", "share_deadly", "share_other", "times_more")], 30),
      digits = 3, row.names = FALSE)

top_words <- head(words, 20)
p <- ggplot(top_words, aes(x = times_more, y = reorder(word, times_more))) +
  geom_col(fill = blue, width = 0.7) +
  geom_text(aes(label = paste0(round(times_more), "x")), hjust = -0.15, size = 2.9,
            colour = ink) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.1))) +
  labs(title = "The words of deadly storm reports",
       subtitle = paste0("How many times more often a word appears in reports of deadly events ",
                         "than in other reports.\nWords that only say someone died are left out."),
       x = "Times more common in deadly reports", y = NULL,
       caption = "Source: NOAA Storm Events narratives, 1996-2025 (words in at least 100 deadly reports)")
save_plot(p, "q4_words_deadly", height = 5.5)


# -----------------------------------------------------------------------------
# 5. Where the heat death counts come from
# -----------------------------------------------------------------------------
# Many heat reports name their source. If more heat deaths come from health
# department or medical examiner counts, part of the rise in heat deaths
# (Q2) is better counting.

health_source <- "medical examiner|public health|health department|department of health|coroner"
heat_source <- q(paste0("
  SELECT year,
         CASE WHEN regexp_matches(lower(event_narrative), '", health_source, "')
              THEN 'Report cites a health department or medical examiner'
              ELSE 'Other reports or no report' END AS source,
         sum(", deaths, ") AS deaths
  FROM storms JOIN event_groups USING (event_type)
  WHERE event_group = 'Heat' AND ", deaths, " > 0
  GROUP BY 1, 2 ORDER BY 1, 2"))
heat_source$deaths[is.na(heat_source$deaths)] <- 0
cat("\n=== Heat deaths by year and source of the count\n")
by_source <- aggregate(deaths ~ source + (year >= 2016), heat_source, sum)
print(by_source)

heat_source$source <- factor(heat_source$source,
                             levels = c("Other reports or no report",
                                        "Report cites a health department or medical examiner"))
p <- ggplot(heat_source, aes(x = year, y = deaths, fill = source)) +
  geom_col(width = 0.8) +
  scale_fill_manual(values = c("Other reports or no report" = grey,
                               "Report cites a health department or medical examiner" = blue),
                    name = NULL) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.05))) +
  theme(legend.position = "top", legend.justification = "left", legend.direction = "vertical") +
  labs(title = "Since 2018, most heat deaths come from health department counts",
       subtitle = "Heat deaths each year, by what the storm report says about the source",
       x = NULL, y = "Deaths",
       caption = "Source: NOAA Storm Events narratives")
save_plot(p, "q4_heat_death_sources")


dbDisconnect(con, shutdown = TRUE)
cat("\nDone. Charts are in", out_dir, "\n")
