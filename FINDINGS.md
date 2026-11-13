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
- Caution: probably both real and better counting. Heat got worse, and local health
  officials started counting heat deaths more carefully in the 2010s. (Check a source before
  saying this on a slide.)

---

## Q3. Which storms become federal disasters?

*Coming next (`R/06_fema.R`).*

## Q4. What do the storm narratives say?

*Coming (`R/07_text.R`).*

## Killer Plot

*Coming (`R/08_killer_plot.R` and the Shiny app).*

---

## Limitations (for the last slide)

- **Reporting changed over time**, so counts of small events rise for reasons other than weather.
- **Damage is often missing or filled in late**, especially for the latest years and for small events.
- **Hurricane flooding** is often recorded as a flood, which splits hurricane damage.
- **Zones are not counties:** 41% of events are recorded by forecast zone, which affects linking to FEMA.
- **Rates per person** use 2020 population for all 30 years.
