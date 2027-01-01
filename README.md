# NYC 311 service tracker

Which New York council districts wait longest for the city to answer a complaint?

This project follows four kinds of 311 request: heat and hot water, missed trash,
damaged trees and rodents. It is in progress. The pull, cleaning and
measuring steps work; the dashboard and daily refresh come next.

## Run it

You need Python 3.12 or later.

```shell
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
python pull.py                   # downloads about 450 MB, usually in a minute or two
dbt build --profiles-dir .       # cleans the data and runs the tests
```

No account is needed. To raise the city's request limit, set `NYC_APP_TOKEN` to a
free NYC Open Data app token.

## How it works

1. `pull.py` downloads one month at a time from the city's
   [311 data](https://data.cityofnewyork.us/Social-Services/311-Service-Requests-from-2020-to-Present/erm2-nwe9/about_data),
   then checks the row count against the city's own total.
2. `models/clean_requests.sql` standardizes names and labels rows that should be left out.
3. `models/measured_requests.sql` decides which requests count and whether each was on time.
   `district_month.sql` and `district_summary.sql` add them up.
4. The data tests stop the run if something looks wrong.

## Cleaning rules

No row is deleted. Each one left out carries a reason in `exclusion_reason`.
Counts are from the pull on January 1, 2027, which had 860,857 requests.

| Rule | Rows left out |
| --- | --- |
| Rodent requests before May 2026, because closing times were not really recorded | 38,014 |
| No council district | 1,168 |
| Answered before it was opened | 183 |
| Opened and answered in the same second | 54 |

Two gaps in the 311 data are filled:

- **Heat closing dates.** The 311 feed never shows a closing date for many 2026 heat
  requests that are in fact closed. When it has none, the tracker uses the date from
  the [housing department's records](https://data.cityofnewyork.us/d/ygpa-z7cr), but
  only if every problem in that complaint is closed. This fills 19,198 requests.
- **Tree work orders.** When Parks schedules work but leaves the request open, the
  date of that update counts as the answer. This covers 8,257 requests, which are
  still shown as open.

Duplicates, where someone had already reported the same problem, are labelled but kept.

## How slow is measured

The measure is the share of requests answered on time. Answered means closed or,
for damaged trees, scheduled as a work order. The time limits come
from the Mayor's Management Report for fiscal 2026
([housing](https://www.nyc.gov/assets/operations/downloads/pdf/mmr2026/hpd.pdf),
[sanitation](https://www.nyc.gov/assets/operations/downloads/pdf/mmr2026/dsny.pdf),
[parks](https://www.nyc.gov/assets/operations/downloads/pdf/mmr2026/dpr.pdf),
[health](https://www.nyc.gov/assets/operations/downloads/pdf/mmr2026/dohmh.pdf)).
Change them in `seeds/problem_limits.csv`.

| Problem | On time means answered within |
| --- | --- |
| Heat and hot water | 5 days |
| Missed trash | 5 days |
| Damaged tree | 8 days |
| Rodent | 14 days |

The report's 8 days is for fallen branches. This project applies it to all tree damage.

- Requests with no answer yet count as late.
- A month is measured only once its last request is 30 days old.
- Duplicates are left out, so one building with many callers does not dominate.
- A district is called slow if it is at least 10 points below the city's share
  over the latest 12 measured months and has at least 100 requests. Both numbers
  are this project's choice, set in `dbt_project.yml`.

## Limits

- These shares are not the city's official scores, which count requests differently. For
  missed trash in fiscal 2026, the city reports 98% and this data gives 83%.
- "Answered" does not prove the problem was fixed. An agency can close a request
  after an inspection, and scheduled tree work can take a year or more.
- Requests show what people report, and some areas may report more than others.
