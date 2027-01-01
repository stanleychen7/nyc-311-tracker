"""Download NYC 311 requests for four problem types into tracker.duckdb.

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

URL = "https://data.cityofnewyork.us/resource/erm2-nwe9.csv"
START = date(2025, 1, 1)
RAW = Path("data/raw")
MAX_ROWS = 500_000  # far above the busiest month, about 90,000

# The city writes heat complaints two ways, so both spellings are listed.
PROBLEMS = [
    "HEAT/HOT WATER",
    "Heat/Hot Water",
    "Missed Collection",
    "Damaged Tree",
    "Rodent",
]
COLUMNS = [
    "unique_key", "created_date", "closed_date", "agency", "complaint_type",
    "descriptor", "status", "resolution_description", "borough",
    "council_district",
]


def months(start, today):
    """Return (first day, first day of next month) pairs up to today."""
    pairs, year, month = [], start.year, start.month
    while date(year, month, 1) <= today:
        next_year, next_month = (year + 1, 1) if month == 12 else (year, month + 1)
        pairs.append((date(year, month, 1), date(next_year, next_month, 1)))
        year, month = next_year, next_month
    return pairs


def ask_city(params):
    """Send one request to the city, retrying if it is busy or slow."""
    token = os.environ.get("NYC_APP_TOKEN")  # optional; raises the rate limit
    headers = {"X-App-Token": token} if token else {}
    for attempt in range(5):
        try:
            reply = requests.get(URL, params=params, headers=headers, timeout=90)
        except (requests.Timeout, requests.ConnectionError):
            time.sleep(5 * (attempt + 1))
            continue
        if reply.status_code == 429 or reply.status_code >= 500:
            time.sleep(5 * (attempt + 1))
            continue
        reply.raise_for_status()
        return reply.content
    raise RuntimeError("The city's site did not respond after 5 tries.")


def where(start, end):
    names = ", ".join(f"'{p}'" for p in PROBLEMS)
    return (f"created_date >= '{start}' and created_date < '{end}' "
            f"and complaint_type in ({names})")


def download(month):
    start, end = month
    content = ask_city({
        "$select": ",".join(COLUMNS),
        "$where": where(start, end),
        "$limit": MAX_ROWS,
    })
    (RAW / f"{start}.csv").write_bytes(content)
    print(f"{start:%Y-%m} downloaded", flush=True)


def load():
    """Put every downloaded month into one DuckDB table and count the rows."""
    with duckdb.connect("tracker.duckdb") as con:
        con.execute(f"""
            create or replace table raw_requests as
            select * from read_csv('{RAW}/*.csv', header = true,
                                   all_varchar = true, parallel = false)
        """)
        return con.sql("select count(*) from raw_requests").fetchall()[0][0]


def main():
    shutil.rmtree(RAW, ignore_errors=True)
    RAW.mkdir(parents=True)
    todo = months(START, date.today())
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(download, todo))

    # Ask the city how many rows we should have, then compare.
    answer = ask_city({"$select": "count(*) as n",
                       "$where": where(START, todo[-1][1])}).decode()
    expected = int(answer.splitlines()[1].strip('"'))
    found = load()
    print(f"{found:,} rows saved; the city reports {expected:,}")
    if expected == 0 or abs(found - expected) > expected * 0.001:
        raise RuntimeError("Row counts do not match. The download is incomplete.")


if __name__ == "__main__":
    main()
