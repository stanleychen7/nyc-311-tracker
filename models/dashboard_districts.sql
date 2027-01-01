select
    s.problem,
    l.limit_days,
    s.council_district,
    'District ' || s.council_district as district_name,
    p.borough,
    p.latitude,
    p.longitude,
    s.requests,
    s.still_open,
    s.pct_on_time,
    s.city_pct_on_time,
    s.points_vs_city,
    s.points_vs_last_year,
    case when s.is_slow then 'Slow' else 'Not slow' end as speed,
    (select cast(max(opened_at) as date) from {{ ref('clean_requests') }}) as data_through
from {{ ref('district_summary') }} s
join {{ ref('district_places') }} p on s.council_district = p.council_district
join {{ ref('problem_limits') }} l on s.problem = l.problem
