-- One row per district and month, plus a "Citywide" row for each month.
select
    problem,
    month,
    case when grouping(council_district) = 1 then 'Citywide'
         else 'District ' || council_district end as area,
    sum(requests) as requests,
    round(100.0 * sum(answered_on_time) / sum(requests), 1) as pct_on_time
from {{ ref('district_month') }}
group by grouping sets ((problem, month, council_district), (problem, month))
