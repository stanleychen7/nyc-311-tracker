# NYC 311 service tracker

Which New York council districts wait longest for the city to close a complaint?

This project follows four kinds of 311 request: heat and hot water, missed trash,
damaged trees and rodents. It is in progress. The pull, cleaning and
measuring steps work; the dashboard and daily refresh come next.

## Run it

You need Python 3.12 or later.

```shell
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
python pull.py                   # downloads about 370 MB, usually in a minute or two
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
| Closed before it was opened | 137 |
| Opened and closed in the same second | 46 |

Two more situations are labelled but kept:

- **Duplicates.** Someone had already reported the same problem.
- **Work orders.** Parks closed the request by scheduling the work, not finishing it.

## How slow is measured

The measure is the share of requests closed on time. The time limits are this
project's choice, not city targets. Change them in `seeds/problem_limits.csv`.

| Problem | On time means closed within |
| --- | --- |
| Heat and hot water | 3 days |
| Missed trash | 3 days |
| Damaged tree | 7 days |
| Rodent | 14 days |

- Requests still open count as late.
- A month is measured only once its last request is 30 days old.
- Duplicates are left out, so one building with many callers does not dominate.
- Work orders count as closed. Counting them as not closed changes 2 of the 10
  slowest districts for damaged trees.
- A district is called slow if it is at least 10 points below the city's share
  over the latest 12 measured months and has at least 100 requests. Both numbers
  are settings in `dbt_project.yml`.

## Limits

- "Closed" means the agency finished its process. It does not prove the problem was fixed.
- Requests show what people report, and some areas may report more than others.
