"""Send the two dashboard tables to Google Sheets.

Needs two environment variables:
  GOOGLE_KEY  the service account key (the whole JSON text)
  SHEET_ID    the long id in the Sheet's web address
"""
import json
import os
from datetime import date

import duckdb
import gspread

TABS = {
    "Districts": "select * from dashboard_districts order by problem, council_district",
    "Quarters": "select * from dashboard_quarters order by problem, area, quarter_start",
}


def read_table(con, query):
    """Return the header and rows, with dates as text that Sheets understands."""
    result = con.execute(query)
    header = [column[0] for column in result.description]
    rows = [
        [v.isoformat() if isinstance(v, date) else
         float(v) if v is not None and not isinstance(v, (str, int, float)) else
         "" if v is None else v
         for v in row]
        for row in result.fetchall()
    ]
    return header, rows


def main():
    with duckdb.connect("tracker.duckdb", read_only=True) as con:
        tables = {tab: read_table(con, query) for tab, query in TABS.items()}
    for tab, (_, rows) in tables.items():
        if not rows:
            raise RuntimeError(f"{tab} is empty, so nothing was published.")

    book = gspread.service_account_from_dict(
        json.loads(os.environ["GOOGLE_KEY"])
    ).open_by_key(os.environ["SHEET_ID"])
    existing = {sheet.title: sheet for sheet in book.worksheets()}

    for tab, (header, rows) in tables.items():
        size = {"rows": len(rows) + 1, "cols": len(header)}
        sheet = existing.get(tab) or book.add_worksheet(tab, **size)
        sheet.clear()
        sheet.resize(**size)
        sheet.update([header] + rows, value_input_option="USER_ENTERED")
        print(f"{tab}: {len(rows):,} rows published")


if __name__ == "__main__":
    main()
