select
    problem,
    council_district,
    month,
    count(*) as requests,
    count(*) filter (where on_time) as answered_on_time,
    count(*) filter (where still_open) as still_open
from {{ ref('measured_requests') }}
group by all
