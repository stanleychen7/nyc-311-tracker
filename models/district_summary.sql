-- The latest 12 measured months for each district, next to the whole city.

with latest as (

    select max(month) as last_month, min(month) as first_month
    from {{ ref('district_month') }}

),

labelled as (

    select
        d.*,
        d.month > l.last_month - interval 12 month as is_current,
        -- Year-over-year uses only months that exist in both years.
        d.month > l.last_month - interval 12 month
            and d.month - interval 12 month >= l.first_month as is_this_year,
        d.month <= l.last_month - interval 12 month
            and d.month > l.last_month - interval 24 month as is_last_year
    from {{ ref('district_month') }} d
    cross join latest l

),

totals as (

    select
        problem,
        council_district,
        sum(requests) filter (where is_current) as requests,
        sum(closed_on_time) filter (where is_current) as closed_on_time,
        sum(still_open) filter (where is_current) as still_open,
        100.0 * sum(closed_on_time) filter (where is_this_year)
            / sum(requests) filter (where is_this_year) as pct_this_year,
        100.0 * sum(closed_on_time) filter (where is_last_year)
            / sum(requests) filter (where is_last_year) as pct_last_year
    from labelled
    group by all
    having sum(requests) filter (where is_current) > 0

),

compared as (

    select
        *,
        100.0 * closed_on_time / requests as pct_on_time,
        100.0 * sum(closed_on_time) over (partition by problem)
            / sum(requests) over (partition by problem) as city_pct_on_time
    from totals

)

select
    problem,
    council_district,
    requests,
    still_open,
    round(pct_on_time, 1) as pct_on_time,
    round(city_pct_on_time, 1) as city_pct_on_time,
    round(pct_on_time - city_pct_on_time, 1) as points_vs_city,
    round(pct_this_year - pct_last_year, 1) as points_vs_last_year,
    -- Small districts can look slow by chance, so they need 100 requests.
    requests >= 100 and pct_on_time <= city_pct_on_time - 10 as is_slow
from compared
