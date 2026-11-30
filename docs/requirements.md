# Requirements

## Goal
Measure how punctual US domestic flights were in July–September 2026, and find which airlines, routes, airports and times concentrate delays and cancellations, and why.

## Business questions
| # | Question | Main metric |
| --- | --- | --- |
| 1 | Which airlines are most and least punctual? | On-time rate by carrier |
| 2 | Which airlines cancel the most, and for what reason? | Cancellation rate by carrier and reason |
| 3 | Which routes have the worst delays? (routes with at least 300 flights) | Average arrival delay by route |
| 4 | Which airports are the worst places to depart from? | Departure on-time rate by origin |
| 5 | What causes the delays? | Share of delay minutes by cause |
| 6 | How does punctuality change by month? | On-time rate by month |
| 7 | Which day of the week is best and worst to fly? | On-time rate by day of week |
| 8 | Does the time of day matter? | On-time rate by scheduled departure hour |
| 9 | Do delays build up during the day? | Late-aircraft minutes by hour |
| 10 | Which aircraft (tail numbers) accumulate the most delay? | Total delay minutes by tail number |

## Metric definitions
Definitions follow BTS conventions.

- **Flight operated**: `cancelled = 0` and `diverted = 0`.
- **On time**: an operated flight that arrives less than 15 minutes late (`arr_del15 = 0`).
- **On-time rate** = on-time flights ÷ operated flights.
- **Cancellation rate** = cancelled flights ÷ scheduled flights (all rows).
- **Average delay**: the mean of `arr_delay` over operated flights. Early arrivals count as negative values.
- **Delay minutes by cause**: the sum of `carrier_delay`, `weather_delay`, `nas_delay`, `security_delay` and `late_aircraft_delay`. BTS only fills these when the arrival delay is 15 minutes or more.

## Scope
- 1,810,625 scheduled flights, 1 Jul – 30 Sep 2026.
- 12 reporting carriers and about 350 airports.
- US domestic flights only. BTS does not include international flights in this dataset.
- Times are local to each airport.

## Data model (star schema)
```
                 dim_date
                    │
dim_carrier ── fact_flights ── dim_airport (origin)
                    │      └── dim_airport (destination)
             dim_cancellation
```
- **fact_flights**: one row per scheduled flight, with times, delays, status and delay causes.
- **dim_date**: calendar attributes (month, day of week, weekend flag).
- **dim_carrier**: carrier code → airline name.
- **dim_airport**: BTS airport ID → IATA code, name, city, state. It is used twice in the fact table, once for origin and once for destination.
- **dim_cancellation**: code → reason (Carrier, Weather, National Air System, Security).

Loading goes through text staging tables (`stg_*`). There, empty strings become `NULL`, the `FL_DATE` text becomes a `DATE`, and decimals like `27.00` become integers.

## Deliverables
1. `sql/01_schema.sql` creates the database and tables.
2. `sql/02_load.sql` handles staging, the transform and the checks.
3. `sql/03_reports.sql` answers the 10 questions above, plus views for Power BI.
4. `oracle/` holds 3 queries rewritten in Oracle SQL.
5. `dashboard/` holds the Power BI report.
6. A final summary in English, in the main README.
