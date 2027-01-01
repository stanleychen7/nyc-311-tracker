-- One row per district for each three months, plus a "Whole city" row.
-- Single months jump around too much in small districts to show a trend.

with quarters as (

    -- Only full quarters, so a half-finished one is not compared with the rest.
    -- Rodent data starts in May 2026, so its first full quarter is July to September.
    select problem, date_trunc('quarter', month) as quarter
    from {{ ref('district_month') }}
    group by all
    having count(distinct month) = 3

)

select
    d.problem,
    cast(q.quarter as date) as quarter_start,
    strftime(q.quarter, '%b') || '-' || strftime(q.quarter + interval 2 month, '%b %Y') as quarter,
    case when grouping(d.council_district) = 1 then 'Whole city'
         else 'District ' || d.council_district end as area,
    sum(d.requests) as requests,
    round(100.0 * sum(d.answered_on_time) / sum(d.requests), 1) as pct_on_time
from {{ ref('district_month') }} d
join quarters q
    on d.problem = q.problem and date_trunc('quarter', d.month) = q.quarter
group by grouping sets (
    (d.problem, q.quarter, d.council_district),
    (d.problem, q.quarter)
)
