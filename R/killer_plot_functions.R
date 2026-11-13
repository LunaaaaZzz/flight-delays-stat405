# =============================================================================
# killer_plot_functions.R - The Killer Plot, drawn with grid only
# =============================================================================
#
# A tile map of the U.S.: one square per state, placed roughly where the
# state is. In each square:
#   - the fill: how much harm per resident per year (light = little,
#     dark blue = a lot)
#   - the line: the yearly total, 1996-2025 (each square has its own scale,
#     so it shows the shape of the 30 years, not the size)
#   - top left: the state; top right: the 30-year total
#   - bottom: for all storms, the storm group that did the most harm there
#
# Used by R/08_killer_plot.R (saves the PNGs) and shiny/app.R (the app).
# Needs only the grid package, which comes with R.
#
#   killer_plot(data, states, group = "All storms", measure = "deaths")
#     data     data/killer_plot_data.csv: state_name, year, event_group,
#              deaths, injuries, damage (2025 dollars)
#     states   data/states.csv (for population)
#     group    "All storms" or one of the 10 storm groups
#     measure  "deaths", "injuries" or "damage"
# =============================================================================

library(grid)

# Where each state's square goes: row 1 is the top, column 1 the left
tile_layout <- data.frame(
  abbr = c("AK", "ME",
           "WI", "VT", "NH",
           "WA", "ID", "MT", "ND", "MN", "IL", "MI", "NY", "MA",
           "OR", "NV", "WY", "SD", "IA", "IN", "OH", "PA", "NJ", "CT", "RI",
           "CA", "UT", "CO", "NE", "MO", "KY", "WV", "VA", "MD", "DE",
           "AZ", "NM", "KS", "AR", "TN", "NC", "SC", "DC",
           "OK", "LA", "MS", "AL", "GA",
           "HI", "TX", "FL", "PR"),
  state_name = c("Alaska", "Maine",
                 "Wisconsin", "Vermont", "New Hampshire",
                 "Washington", "Idaho", "Montana", "North Dakota", "Minnesota", "Illinois",
                 "Michigan", "New York", "Massachusetts",
                 "Oregon", "Nevada", "Wyoming", "South Dakota", "Iowa", "Indiana", "Ohio",
                 "Pennsylvania", "New Jersey", "Connecticut", "Rhode Island",
                 "California", "Utah", "Colorado", "Nebraska", "Missouri", "Kentucky",
                 "West Virginia", "Virginia", "Maryland", "Delaware",
                 "Arizona", "New Mexico", "Kansas", "Arkansas", "Tennessee", "North Carolina",
                 "South Carolina", "District of Columbia",
                 "Oklahoma", "Louisiana", "Mississippi", "Alabama", "Georgia",
                 "Hawaii", "Texas", "Florida", "Puerto Rico"),
  row = c(1, 1,
          2, 2, 2,
          3, 3, 3, 3, 3, 3, 3, 3, 3,
          4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
          5, 5, 5, 5, 5, 5, 5, 5, 5, 5,
          6, 6, 6, 6, 6, 6, 6, 6,
          7, 7, 7, 7, 7,
          8, 8, 8, 8),
  col = c(1, 12,
          7, 11, 12,
          2, 3, 4, 5, 6, 7, 8, 10, 11,
          2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
          2, 3, 4, 5, 6, 7, 8, 9, 10, 11,
          3, 4, 5, 6, 7, 8, 9, 10,
          5, 6, 7, 8, 9,
          1, 5, 10, 12)
)

# Short names that fit in a square
group_short <- c("Heat" = "Heat", "Winter & cold" = "Winter", "Flood" = "Flood",
                 "Tornado" = "Tornado", "Thunderstorm" = "T-storm",
                 "Hurricane & tropical" = "Hurricane", "Coast & sea" = "Coast/sea",
                 "Wind" = "Wind", "Fire & drought" = "Fire", "Other" = "Other")

measure_words <- list(
  deaths   = list(name = "deaths",   rate = "Deaths per million residents per year"),
  injuries = list(name = "injuries", rate = "Injuries per million residents per year"),
  damage   = list(name = "damage",   rate = "Damage per resident per year (2025 dollars)")
)

# Light to dark blue, and a neutral grey for "none". One hue only: a map
# cannot tell 10 storm-group colours apart, so the group is written as a word.
fill_steps <- c("#cde2fb", "#86b6ef", "#3987e5", "#1c5cab", "#0d366b")
fill_none  <- "#efeee9"
ink        <- "#2b2b29"

format_total <- function(x, measure) {
  if (measure != "damage") return(format(round(x), big.mark = ","))
  ifelse(x >= 1e9, paste0("$", formatC(x / 1e9, format = "f", digits = 1), "B"),
  ifelse(x >= 1e6, paste0("$", round(x / 1e6), "M"),
  ifelse(x >= 1e3, paste0("$", round(x / 1e3), "K"), paste0("$", round(x)))))
}

format_rate <- function(x, measure) {
  r <- trimws(formatC(x, format = "fg", digits = 2, big.mark = ","))
  if (measure == "damage") paste0("$", r) else r
}

# Summarise the data for one group and measure: one row per state, plus the
# 30 yearly values
killer_plot_summary <- function(data, states, group = "All storms", measure = "deaths") {
  d <- if (group == "All storms") data else data[data$event_group == group, ]
  d$value <- d[[measure]]

  years <- 1996:2025
  out <- merge(tile_layout, states[, c("state_name", "pop_2020")], by = "state_name")
  out$total <- 0
  out$rate  <- 0
  out$top_group <- NA_character_
  out$yearly <- vector("list", nrow(out))

  for (i in seq_len(nrow(out))) {
    s <- d[d$state_name == out$state_name[i], ]
    by_year <- tapply(s$value, factor(s$year, levels = years), sum)
    by_year[is.na(by_year)] <- 0
    out$yearly[[i]] <- as.numeric(by_year)
    out$total[i] <- sum(by_year)
    out$rate[i]  <- out$total[i] / 30 / out$pop_2020[i] * if (measure == "damage") 1 else 1e6
    if (group == "All storms" && out$total[i] > 0) {
      by_group <- tapply(s$value, s$event_group, sum)
      out$top_group[i] <- names(which.max(by_group))
    }
  }
  out
}

# Five classes of the rate, by quantiles of the states that had any harm
rate_classes <- function(rate) {
  pos <- rate[rate > 0]
  if (length(pos) == 0) return(list(class = rep(0, length(rate)), breaks = numeric(0)))
  breaks <- unique(signif(quantile(pos, c(0.2, 0.4, 0.6, 0.8), names = FALSE), 2))
  cls <- ifelse(rate > 0, findInterval(rate, breaks) + 1, 0)
  list(class = cls, breaks = breaks)
}

killer_plot <- function(data, states, group = "All storms", measure = "deaths") {
  stopifnot(measure %in% names(measure_words))
  s  <- killer_plot_summary(data, states, group, measure)
  rc <- rate_classes(s$rate)
  s$fill <- ifelse(rc$class == 0, fill_none, fill_steps[pmax(rc$class, 1)])
  s$dark <- rc$class >= 3                       # white text and line on dark squares

  what  <- if (group == "All storms") "Storm" else group
  title <- paste0(what, " ", measure_words[[measure]]$name, " by state, 1996-2025")
  grand <- format_total(sum(s$total), measure)
  if (measure == "damage") grand <- paste(grand, "in 2025 dollars")
  subtitle <- paste0("U.S. total: ", grand,
                     ". Color: ", tolower(measure_words[[measure]]$rate), ".")

  grid.newpage()
  grid.rect(gp = gpar(fill = "white", col = NA))

  # Page: title, map, legend, note
  pushViewport(viewport(layout = grid.layout(4, 1, heights = unit(
    c(0.95, 1, 0.75, 0.35), c("inches", "null", "inches", "inches")))))

  # Title
  pushViewport(viewport(layout.pos.row = 1))
  grid.text(title, x = unit(0.3, "inches"), y = unit(1, "npc") - unit(0.3, "inches"),
            just = c("left", "top"), gp = gpar(fontsize = 17, fontface = "bold", col = ink))
  grid.text(subtitle, x = unit(0.3, "inches"), y = unit(1, "npc") - unit(0.62, "inches"),
            just = c("left", "top"), gp = gpar(fontsize = 10.5, col = "#55554f"))
  popViewport()

  # Map: 8 rows x 12 columns of squares
  pushViewport(viewport(layout.pos.row = 2))
  pushViewport(viewport(width = 0.96, height = 0.98,
                        layout = grid.layout(8, 12, respect = TRUE)))
  years <- 1996:2025
  for (i in seq_len(nrow(s))) {
    pushViewport(viewport(layout.pos.row = s$row[i], layout.pos.col = s$col[i]))
    pushViewport(viewport(width = 0.93, height = 0.93))
    text_col <- if (s$dark[i]) "white" else ink
    line_col <- if (s$dark[i]) "white" else "#0d366b"

    grid.rect(gp = gpar(fill = s$fill[i], col = NA))
    grid.text(s$abbr[i], x = unit(3, "pt"), y = unit(1, "npc") - unit(3, "pt"),
              just = c("left", "top"), gp = gpar(fontsize = 9, fontface = "bold", col = text_col))
    grid.text(format_total(s$total[i], measure), x = unit(1, "npc") - unit(3, "pt"),
              y = unit(1, "npc") - unit(3.5, "pt"), just = c("right", "top"),
              gp = gpar(fontsize = 6, col = text_col))
    if (!is.na(s$top_group[i])) {
      grid.text(group_short[[s$top_group[i]]], x = unit(3, "pt"), y = unit(3, "pt"),
                just = c("left", "bottom"), gp = gpar(fontsize = 6.5, col = text_col))
    }

    # The 30-year line, in the middle of the square, on its own scale
    y <- s$yearly[[i]]
    top <- max(y)
    pushViewport(viewport(x = 0.5, y = 0.5, width = 0.84, height = 0.42,
                          xscale = range(years), yscale = c(0, if (top > 0) top else 1)))
    grid.lines(x = years, y = y, default.units = "native",
               gp = gpar(col = line_col, lwd = 1.1))
    popViewport()

    popViewport(2)
  }
  popViewport(2)

  # Legend: the colour classes, and a key to read one square
  pushViewport(viewport(layout.pos.row = 3))
  labels <- c("None")
  if (length(rc$breaks) > 0) {
    b <- sapply(rc$breaks, format_rate, measure = measure)
    labels <- c(labels, paste("Under", b[1]),
                if (length(b) > 1) paste(b[-length(b)], "to", b[-1]),
                paste(b[length(b)], "or more"))
  }
  fills <- c(fill_none, fill_steps[seq_len(length(labels) - 1)])
  grid.text(measure_words[[measure]]$rate, x = unit(0.3, "inches"), y = unit(0.62, "npc"),
            just = c("left", "bottom"), gp = gpar(fontsize = 9, col = ink))
  for (k in seq_along(labels)) {
    x0 <- unit(0.3, "inches") + unit((k - 1) * 1.15, "inches")
    grid.rect(x = x0, y = unit(0.42, "npc"), width = unit(0.25, "inches"),
              height = unit(0.17, "inches"), just = c("left", "center"),
              gp = gpar(fill = fills[k], col = NA))
    grid.text(labels[k], x = x0 + unit(0.3, "inches"), y = unit(0.42, "npc"),
              just = c("left", "center"), gp = gpar(fontsize = 7.5, col = ink))
  }

  # Key square, bottom right
  key_x <- unit(1, "npc") - unit(3.4, "inches")
  pushViewport(viewport(x = key_x, y = 0.5, width = unit(0.62, "inches"),
                        height = unit(0.62, "inches"), just = c("left", "center")))
  grid.rect(gp = gpar(fill = fill_steps[2], col = NA))
  grid.text("ST", x = unit(3, "pt"), y = unit(1, "npc") - unit(3, "pt"),
            just = c("left", "top"), gp = gpar(fontsize = 9, fontface = "bold", col = ink))
  grid.text("total", x = unit(1, "npc") - unit(3, "pt"), y = unit(1, "npc") - unit(3.5, "pt"),
            just = c("right", "top"), gp = gpar(fontsize = 6, col = ink))
  if (group == "All storms") {
    grid.text("group", x = unit(3, "pt"), y = unit(3, "pt"), just = c("left", "bottom"),
              gp = gpar(fontsize = 6.5, col = ink))
  }
  grid.lines(x = c(0.08, 0.3, 0.5, 0.7, 0.92), y = c(0.35, 0.45, 0.4, 0.62, 0.55),
             gp = gpar(col = "#0d366b", lwd = 1.1))
  popViewport()
  key_text <- paste0("State, 30-year total, and the line of\nyearly totals 1996-2025 ",
                     "(own scale\nin each square)",
                     if (group == "All storms") paste0(".\nBottom: the storm group with the most ",
                                                       measure_words[[measure]]$name, ".")
                     else ".")
  grid.text(key_text, x = key_x + unit(0.72, "inches"), y = 0.5, just = c("left", "center"),
            gp = gpar(fontsize = 7.5, col = ink, lineheight = 1.05))
  popViewport()

  # Note
  pushViewport(viewport(layout.pos.row = 4))
  grid.text(paste0("Rates use the 2020 population. Damage: property and crops, in 2025 dollars. ",
                   "Sources: NOAA Storm Events; Census; BLS consumer price index."),
            x = unit(0.3, "inches"), y = 0.5, just = c("left", "center"),
            gp = gpar(fontsize = 7.5, col = "#6b6b66"))
  popViewport(2)

  invisible(s)
}
