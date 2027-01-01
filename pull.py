"""Download NYC 311 requests, plus housing closing dates, into tracker.duckdb.

One request per month keeps each download small. Large multi-month pages
timed out when this was first tried.
"""
import os
import shutil
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from pathlib import Path

import duckdb
import requests

SITE = "https://data.cityofnewyork.us/resource"
START = date(2025, 1, 1)
RAW = Path("data/raw")
MAX_ROWS = 500_000  # far above the busiest month, about 90,000

# The city writes heat complaints two ways, so both spellings are listed.
SOURCES = {
    "raw_requests": {
        "dataset": "erm2-nwe9",  # 311 Service Requests from 2020 to Present
        "date_column": "created_date",
        "only": "complaint_type in ('HEAT/HOT WATER', 'Heat/Hot Water', "
                "'Missed Collection', 'Damaged Tree', 'Rodent')",
        "columns": "unique_key, created_date, closed_date, agency, complaint_type, "
                   "descriptor, status, resolution_description, "
                   "resolution_action_updated_date, borough, council_district",
    },
    # The 311 feed never receives the closing date of some heat complaints.
    # The housing department's own records have it.
    "raw_housing": {
        "dataset": "ygpa-z7cr",  # Housing Maintenance Code Complaints and Problems
        "date_column": "received_date",
        "only": "major_category = 'HEAT/HOT WATER'",
        "columns": "problem_id, unique_key, problem_status, problem_status_date",
    },
}


def months(start, today):
    """Return (first day, first day of next month) pairs up to today."""
    pairs, year, month = [], start.year, start.month
    while date(year, month, 1) <= today:
        next_year, next_month = (year + 1, 1) if month == 12 else (year, month + 1)
        pairs.append((date(year, month, 1), date(next_year, next_month, 1)))
        year, month = next_year, next_month
    return pairs


def ask_city(dataset, params):
    """Send one request to the city, retrying if it is busy or slow."""
    token = os.environ.get("NYC_APP_TOKEN")  # optional; raises the rate limit
    headers = {"X-App-Token": token} if token else {}
    for attempt in range(5):
        try:
            reply = requests.get(f"{SITE}/{dataset}.csv", params=params,
                                 headers=headers, timeout=90)
        except (requests.Timeout, requests.ConnectionError):
            time.sleep(5 * (attempt + 1))
            continue
        if reply.status_code == 429 or reply.status_code >= 500:
            time.sleep(5 * (attempt + 1))
            continue
        reply.raise_for_status()
        return reply.content
    raise RuntimeError("The city's site did not respond after 5 tries.")


def where(source, start, end):
    column = source["date_column"]
    return f"{column} >= '{start}' and {column} < '{end}' and {source['only']}"


def download(job):
    table, (start, end) = job
    source = SOURCES[table]
    content = ask_city(source["dataset"], {
        "$select": source["columns"],
        "$where": where(source, start, end),
        "$limit": MAX_ROWS,
    })
    (RAW / table / f"{start}.csv").write_bytes(content)
    print(f"{table} {start:%Y-%m} downloaded", flush=True)


def load(table):
    """Put every downloaded month into one DuckDB table and count the rows."""
    with duckdb.connect("tracker.duckdb") as con:
        con.execute(f"""
            create or replace table {table} as
            select * from read_csv('{RAW}/{table}/*.csv', header = true,
                                   all_varchar = true, parallel = false)
        """)
        return con.sql(f"select count(*) from {table}").fetchall()[0][0]


def main():
    shutil.rmtree(RAW, ignore_errors=True)
    for table in SOURCES:
        (RAW / table).mkdir(parents=True)
    todo = months(START, date.today())
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(download, [(t, m) for t in SOURCES for m in todo]))

    for table, source in SOURCES.items():
        # Ask the city how many rows we should have, then compare.
        answer = ask_city(source["dataset"], {
            "$select": "count(*) as n",
            "$where": where(source, START, todo[-1][1]),
        }).decode()
        expected = int(answer.splitlines()[1].strip('"'))
        found = load(table)
        print(f"{table}: {found:,} rows saved; the city reports {expected:,}")
        if expected == 0 or abs(found - expected) > expected * 0.001:
            raise RuntimeError("Row counts do not match. The download is incomplete.")


if __name__ == "__main__":
    main()
