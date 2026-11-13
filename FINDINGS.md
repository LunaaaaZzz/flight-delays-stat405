# Findings: what to put on the slides

One section per research question. For each chart: the file, a one-line takeaway (usable as
the slide title), the key numbers, and what to be careful about when presenting it.

All charts are PNGs in `output/`. They are made by the scripts in `R/`; you do not need to run
anything to use them. If a number here and a chart ever disagree, tell Luna.

---

## The data (for the intro / method slide)

- **NOAA Storm Events, 1996-2025:** 1,780,730 storm events, each one type of weather in one county
  or forecast zone, with deaths, injuries, damage and a written narrative.
- **FEMA disaster declarations:** 70,596 rows, which counties got federal disaster help.
- **Census state population 2020-2025:** for rates per person.
- **BLS consumer price index:** to convert damage to 2025 dollars ($1 in 1996 = $2.05 in 2025).
- Stored in one DuckDB database and queried with SQL from R.
- NOAA's 56 event types are sorted into **10 groups**: Heat, Flood, Tornado, Thunderstorm,
  Hurricane & tropical, Winter & cold, Wind, Coast & sea, Fire & drought, Other.
- Deaths = direct + indirect. Damage = property + crops.

---

## Q1. Which storms do the most harm, and where and when?

Script: `R/04_what_where.R`. Charts: `output/q1/`.

### `q1_groups_three_measures.png`
**Heat kills the most, tornadoes injure the most, hurricanes cost the most.**
- Deaths: Heat 6,698; Winter & cold 3,927; Flood 3,364; Tornado 2,250.
- Injuries: Tornado 28,857, the most of any group.
- Damage: Hurricane & tropical $250B, Flood $156B (dollars of their own year, not inflation-adjusted).

### `q1_common_vs_deadly.png`
**Hurricanes and heat are rare, but the deadliest per event.**
- Thunderstorms are 806,632 events (45% of all) but cause only 2.5 deaths per 1,000 events.
- Hurricane & tropical: 151 deaths per 1,000 events; Heat: 119.
- Both axes are log scale: say so when presenting.

### `q1_states_death_rate.png`
**Heat makes Arizona and Nevada the deadliest states per person.**
- Arizona 14.2 and Nevada 10.5 storm deaths per million residents per year; about 90% from heat.
- Louisiana is third (8.4), mostly from hurricanes.
- Winter & cold is the top killer in 21 states, Heat in 7, Flood 6, Tornado 6, Coast & sea 5.
- Rates use the 2020 population.

### `q1_states_damage_per_person.png`
**Storm damage per person is highest in Louisiana and Mississippi.**
- Louisiana $694 and Mississippi $371 per resident per year, mostly hurricanes.

### `q1_season_heatmap.png`
**Each storm group kills in its own season.**
- Heat in July, hurricanes in August, tornadoes in April-May, winter in December-February.
- All deaths peak in July (4,715); events peak in June.
- Each row adds to 100%: it shows *when* a group kills, not *how many*.

### `q1_tornado_deaths_by_hour.png`
**Late-night tornadoes kill almost twice as many people per tornado.**
- Tornadoes starting 21:00-5:59: 8.5 deaths per 100 tornadoes. 6:00-20:59: 4.6.
- Likely reason: people are asleep and do not hear warnings.
- Caution: night tornadoes are also slightly more often strong (4% vs 3% are EF3+), so sleep is
  not the whole story.

---

## Q2. Have storms become more frequent, deadlier or more damaging?

Script: `R/05_trends.R`. Charts: `output/q2/`. Damage here is in **2025 dollars**.

**Short answer:** deaths went up, mostly from heat. Storms themselves did not clearly get
stronger or more damaging.

| Measure | Trend per year, 1996-2025 | Significant? |
|---|---|---|
| Events reported | +1.3% | Yes (p < 0.001) |
| Strong tornadoes (EF3+) | -0.8% | No (p = 0.48) |
| Deaths | +2.4% | Yes (p = 0.002) |
| Deaths, without heat | +1.2% | No (p = 0.13) |
| Damage (1996-2023) | +0.3% | No (p = 0.85) |
| Storms with $1B+ damage | -0.2% | No (p = 0.90) |

(Method, if asked: quasi-Poisson regression of yearly counts on year; linear regression of log damage on year.)

### `q2_events_tornadoes_deaths.png`
**More storms are reported each year, but not more strong tornadoes.**
- Events: about 48,000 a year in 1996, about 72,000 in 2025.
- Strong tornadoes, which were always reported, show no rise, so most of the extra events are
  better reporting (more spotters, better radar), not more storms.
- Deaths: about 640 a year in 1996-2005, about 1,050 in 2016-2025. Spikes: 2005 (Katrina),
  2011 (tornado outbreaks).

### `q2_damage_by_year.png`
**Damage jumps in a few hurricane years, with no steady rise.**
- 1996-2025 total: $633B as recorded, $927B in 2025 dollars.
- 2005 (Katrina, Rita, Wilma): $166B. 2017 (Harvey, Irma, Maria): $108B. 2012 (Sandy year): $55B.
- Caution: hurricane flooding is often recorded as "Flood", so part of 2017 is grey.
- Caution: NOAA fills in damage late. 2024 Helene shows only $7B, 2025 almost nothing.

### `q2_deaths_by_group_then_now.png`
**Heat deaths almost tripled; most other groups changed little.**
- Heat: 148 deaths a year (1996-2005) to 399 (2016-2025).
- Fire & drought: 5 to 46 (2018 Camp Fire, 2023 Maui, 2025 Los Angeles).
- Hurricane & tropical went down, 114 to 49, because 2005 Katrina falls in the first period.

### `q2_heat_deaths_by_year.png`
**The rise in heat deaths comes mostly from Arizona and Nevada.**
- Arizona: 51 heat deaths in 1996-2005, 2,701 in 2016-2025. Nevada: 4 to 711.
- All other states: heat deaths fell, -4.6% a year.
- Caution: probably both real and better counting. The narratives show that since 2018 most
  heat deaths come from health department counts (see Q4, `q4_heat_death_sources.png`).

---

## Q3. Which storms become federal disasters?

Script: `R/06_fema.R`. Charts: `output/q3/`. Damage in 2025 dollars.

**How "declared" is defined (say this on the method slide or when asked):** a storm event counts
as declared if a FEMA major-disaster or emergency declaration of a **matching kind** (e.g. a
tornado matches "Tornado" or "Severe Storm", not COVID-19) covered its county on the day it began.
Hurricanes, heat and winter storms are recorded by forecast zone, not county, so for them the
same state is enough. That makes their share an upper bound.

**Short answer:** only 8% of storm events, and 32% of harmful ones (a death or $1M+ damage),
fall under a federal declaration. But those declared events hold **77% of all damage** and only
**29% of all deaths**. Federal disasters follow damage, not deaths.

### `q3_declared_by_group.png`
**Heat kills the most people, but is never a federal disaster.**
- Heat: 6,698 deaths, 0% declared. FEMA has no disaster type for heat.
- Hurricanes: 98% of deaths and 98% of damage declared.
- Tornadoes: 77% of deaths declared. Floods: 51%.
- Coast & sea: 98% of damage declared, but only 8% of deaths. The deaths are mostly rip currents,
  one swimmer at a time, which are never a disaster.
- Thunderstorms: only 6% of deaths and 19% of damage. Many small storms add up but none is big
  enough on its own.
- All ten of the deadliest undeclared events are heat waves (e.g. Arizona 2023, 150 deaths).

### `q3_declared_by_size.png`
**The bigger the storm, the more likely a federal declaration.**
- By damage: 7% of events under $100k are declared, 39% at $1M-$10M, 74% at $100M or more.
- By deaths: 8% with no deaths, 16% with 1 death, 38% with 5 or more.
- Even storms with 5+ deaths are declared less often than storms with $10M+ damage.

### `q3_declared_by_region.png`
**For the same damage, Northeast storms are declared most often.**
- Storms with $10M+ damage: Northeast 82% declared, South 64%, West 45%, Midwest 41%.
- Storms with $1M-$10M damage: Northeast 58%, South 42%, Midwest 34%, West 29%.

### Logistic regression (for a methods or "statistics" slide)
Harmful events, n = 30,006 (heat and fog left out because they are never declared). Odds of a
declaration, holding the other factors fixed:

| Factor | Odds ratio | Meaning |
|---|---|---|
| Damage, per 10x more | 1.35 | 10 times the damage: 35% higher odds |
| At least one death | 1.36 | 36% higher odds than the same storm with no deaths |
| Hurricane (vs flood) | 4.1 | Hurricanes are 4 times as likely as floods |
| Thunderstorm (vs flood) | 0.07 | Thunderstorms are rarely declared, even with the same damage |
| Northeast (vs South) | 1.41 | |
| Midwest (vs South) | 0.83 | |
| West (vs South) | 0.54 | West about half as likely as the South |
| Per decade | 0.96 | Slightly fewer declarations over time (p = 0.03) |

All are significant (p < 0.05).

### Cautions
- The link is by place and date, not a direct ID: NOAA and FEMA do not share a storm ID.
- Zone events (hurricanes, heat, winter, wind) link by state, which can over-count them.
- Fire-fighting grants (FEMA "FM") are left out, so wildfires look less declared than they are.
- Mudslides after wildfires are declared as fires (Montecito, 2018), so floods also match fire
  declarations.

## Q4. What do the storm narratives say?

Script: `R/07_text.R`. Charts: `output/q4/`.

**The text:** 1,090,437 of the 1,780,730 events (61%) have a written narrative, median 86
characters. Of the 13,355 deadly events, 10,148 (76%) have one.

**Method (for the method slide):** keyword patterns (regular expressions) on the narratives, e.g.
"vehicle, car, truck, driving" for *In a vehicle*, and word counts comparing deadly with other
reports. Done in SQL in DuckDB.

**Short answer:** the text says *how* people died, which no column records. Floods kill people in
cars, tornadoes kill people in mobile homes, the sea kills swimmers. It also shows that the rise
in heat deaths (Q2) is partly a change in who counts them.

### `q4_how_people_died.png`
**Floods kill in cars, tornadoes in mobile homes.**
- Flood: 62% of deadly flood reports mention a vehicle (driving into flooded roads).
- Tornado: 61% of deadly tornado reports mention a mobile home.
- Coast & sea: 95% mention the water (swimmers, rip currents, boats).
- Wind: 41% mention a falling tree; hurricanes 33%.
- Winter & cold: 43% mention a vehicle (crashes on icy roads).
- "Other" is mostly dense fog: 85% vehicle crashes.
- Heat reports rarely give a circumstance (see the last chart for why).
- One report can mention several things, so a row does not add to 100%.

### `q4_tornado_mobile_homes.png`
**For the same strength, tornadoes that hit mobile homes kill more often.**
- Among tornadoes whose report says homes were hit, share that killed someone:
  - EF0-EF1: 1.6% with a mobile home vs 0.2% without (about 7 times)
  - EF2: 11.6% vs 3.1% (almost 4 times)
  - EF3-EF5: 46% vs 26%
- Comparing within the same strength rules out "mobile-home tornadoes were just stronger".
- Fits with Q1: tornadoes are the top cause of injuries, and late-night tornadoes are deadlier.

### `q4_words_deadly.png`
**The words of deadly storm reports.**
- Words most over-represented in deadly reports: *exposure* (617 times more common),
  *hypothermia*, *rip current*, *CPR*, *search*, *tried / attempting*, *swimming*,
  *passenger*, *collided*, *capsized*, *crash*, *swept*, *buried*.
- Story: deaths come from exposure (cold and heat), water (rip currents, capsized boats,
  swept away by floods), and vehicles (passenger, collided, crash). *Tried / attempting*: many
  died trying to do something, e.g. cross a flooded road or rescue someone.
- Words that only say someone died ("killed", "fatality") and the standard wording of
  health department reports are left out.

### `q4_heat_death_sources.png`
**Since 2018, most heat deaths come from health department counts.**
- 2016-2025: 72% of heat deaths (2,853 of 3,987) are in reports that cite a health department or
  medical examiner, e.g. "reported by the Maricopa County Department of Public Health".
- 1996-2015: 3% (92 of 2,711).
- **This is the evidence for the Q2 caution:** the jump in Arizona heat deaths starts in 2018,
  when the weather service started taking the county's heat death counts. Part of the rise is
  better counting. (Heat also really did get worse; the data cannot split the two.)
- Good slide to connect Q2 and Q4.

### Cautions
- Keyword patterns miss other wordings and can match the wrong thing (e.g. "trailer" can be a
  truck trailer). Shares are approximate.
- 24% of deadly events have no narrative, and hurricanes have the fewest (214 of 335 deadly events).

## Killer Plot

Scripts: `R/killer_plot_functions.R` (the drawing, `grid` only) and `R/08_killer_plot.R`.
Charts: `output/killer_plot/`. Shiny app: `shiny/app.R`.

**How to open the Shiny app (for the demo):**
1. Pull from GitHub. You do **not** need the database: the app uses `data/killer_plot_data.csv`.
2. Install the package once: `install.packages("shiny")`.
3. In RStudio, open `shiny/app.R` and click **Run App** (top right of the editor).
   Or in the console, from the project folder: `shiny::runApp("shiny")`.
4. Pick a **Storm group** and a **Measure**; the map redraws in a second or two. Below the map is
   a table of the 5 states with the highest rate.
5. Test it on the laptop you will present from, before the day.

**What it is:** a map of the U.S. made of squares, one per state (plus DC and Puerto Rico),
placed roughly where the state is. It puts Q1 (what and where) and Q2 (over time) in one picture.

**How to read one square (say this on the slide):**
- **Color:** how much harm per resident per year. Light blue = little, dark blue = a lot.
  Grey = none.
- **Line inside:** the yearly total from 1996 to 2025. Each square has its own scale, so the line
  shows the *shape* of the 30 years (steady, one spike, rising), not the size.
- **Top left:** the state. **Top right:** the 30-year total.
- **Bottom (all storms only):** the storm group that did the most harm in that state.

**Drawn with `grid` only** (no ggplot): every square, line and label is placed by hand with
`grid.rect()`, `grid.lines()` and `grid.text()` inside viewports.

### `killer_plot_all_deaths.png`
**The North dies of winter, the Southwest of heat, the South of tornadoes and hurricanes.**
- Darkest: Arizona and Nevada (heat; their lines shoot up after 2015), Louisiana and Mississippi
  (hurricanes; one spike in 2005, Katrina), and the northern Plains and Alaska (winter).
- Tornadoes lead in Missouri, Alabama, Arkansas, Tennessee, Oklahoma, Georgia.
- Hawaii's line has one spike at the end: the 2023 Maui fire.

### `killer_plot_all_damage.png`
**Damage is a few huge spikes: hurricanes on the Gulf coast, floods and fires elsewhere.**
- Texas $169B, Louisiana $144B, Florida $120B (2025 dollars).
- Almost every line is one or two spikes: damage comes from a few disasters, not every year.
- Texas and Puerto Rico show "Flood": hurricane flooding (Harvey, Maria) is often recorded as flood.

### `killer_plot_heat_deaths.png`
**Heat deaths: Arizona and Nevada rise; the old heat waves were in the Midwest and East.**
- Arizona (2,780) and Nevada (890) lines climb after 2015.
- Illinois (425, Chicago 1999) and Pennsylvania (420) have early spikes.
- Oregon's spike is the 2021 Pacific Northwest heat wave.

### `killer_plot_tornado_injuries.png`
**Tornado injuries: the South and Plains, from Texas to Kentucky.**
- Alabama 3,774 injuries, Oklahoma 2,340, Tennessee 2,343, Missouri 2,319.
- Alabama's big spike is the April 2011 outbreak; Missouri's is Joplin (2011).

**Suggested demo (about 1 minute):**
1. All storms / Deaths: "the North dies of winter, the Southwest of heat, the South of tornadoes".
2. Switch to Heat: "Arizona and Nevada, and their lines climb after 2015".
3. Switch to Tornado / Injuries: "the South and Plains; Alabama's spike is April 2011".
4. All storms / Damage: "damage is a few hurricane spikes on the Gulf coast".

---

## Limitations (for the last slide)

- **Reporting changed over time**, so counts of small events rise for reasons other than weather.
- **Damage is often missing or filled in late**, especially for the latest years and for small events.
- **Hurricane flooding** is often recorded as a flood, which splits hurricane damage.
- **Zones are not counties:** 41% of events are recorded by forecast zone, so they link to FEMA
  by state only.
- **No shared ID between NOAA and FEMA:** storms and declarations are linked by place, date and kind.
- **Not every event has a narrative** (61% do), and keyword searches are approximate.
- **Who counts the deaths changed:** since 2018 most heat deaths come from health department counts.
- **Rates per person** use 2020 population for all 30 years.
