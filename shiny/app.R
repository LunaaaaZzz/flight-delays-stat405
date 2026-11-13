# =============================================================================
# shiny/app.R - The Killer Plot, interactive
# =============================================================================
#
# Pick a storm group and a measure; the Killer Plot redraws.
# The drawing is the same grid-only function as in R/08_killer_plot.R.
#
# Run from the project folder:   shiny::runApp("shiny")
# or open this file in RStudio and click "Run App".
#
# Needs only data/killer_plot_data.csv and data/states.csv (both on GitHub),
# not the database. Packages: shiny; grid (comes with R)
# =============================================================================

library(shiny)

# Shiny runs the app from the shiny/ folder, so the project folder is one up
root <- if (file.exists("R/killer_plot_functions.R")) "." else ".."
source(file.path(root, "R/killer_plot_functions.R"))

kp     <- read.csv(file.path(root, "data/killer_plot_data.csv"))
states <- read.csv(file.path(root, "data/states.csv"), colClasses = c(state_fips = "character"))

# Storm groups, deadliest first
group_deaths <- sort(tapply(kp$deaths, kp$event_group, sum), decreasing = TRUE)
group_choices <- c("All storms", names(group_deaths))

ui <- fluidPage(
  titlePanel("Which storms hurt America the most? 1996-2025"),
  fluidRow(
    column(3, selectInput("group", "Storm group", choices = group_choices)),
    column(5, radioButtons("measure", "Measure", inline = TRUE,
                           choices = c("Deaths" = "deaths", "Injuries" = "injuries",
                                       "Damage (2025 dollars)" = "damage"))),
    column(4, helpText("Each square is a state. Color: harm per resident per year.",
                       "Line: yearly total 1996-2025 (own scale in each square).",
                       "Bottom word: the storm group that did the most harm there."))
  ),
  plotOutput("map", width = "1056px", height = "768px"),
  h4(textOutput("top_title")),
  tableOutput("top_states")
)

server <- function(input, output, session) {
  summary_now <- reactive(killer_plot_summary(kp, states, input$group, input$measure))

  output$map <- renderPlot(
    killer_plot(kp, states, input$group, input$measure),
    width = 1056, height = 768, res = 96)

  output$top_title <- renderText(
    paste("The 5 states with the most", measure_words[[input$measure]]$name, "per resident"))

  output$top_states <- renderTable({
    s <- summary_now()
    s <- head(s[order(-s$rate), ], 5)
    out <- data.frame(State = s$state_name,
                      Total = format_total(s$total, input$measure),
                      Rate  = sapply(s$rate, format_rate, measure = input$measure))
    names(out)[3] <- measure_words[[input$measure]]$rate
    if (input$group == "All storms") out[["Top storm group"]] <- s$top_group
    out
  })
}

shinyApp(ui, server)
