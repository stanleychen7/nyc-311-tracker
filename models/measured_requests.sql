-- Which requests count, and was each one answered on time?
-- Answered means closed or, for damaged trees, scheduled as a work order.

with months as (

    -- A month counts once its last request is 30 days old. Without this rule
    -- recent months would be judged before slow requests had a chance to be answered.
    select distinct date_trunc('month', opened_at) as month
    from {{ ref('clean_requests') }}
    where date_trunc('month', opened_at) + interval 1 month + interval 30 day
          <= (select max(opened_at) from {{ ref('clean_requests') }})

)

select
    r.unique_key,
    r.problem,
    r.council_district,
    cast(m.month as date) as month,
    r.days_to_answer,
    r.has_work_order,
    l.limit_days,
    -- A request with no answer yet has no days_to_answer, so it counts as late.
    coalesce(r.days_to_answer <= l.limit_days, false) as on_time,
    r.closed_at is null as still_open
from {{ ref('clean_requests') }} r
join months m on date_trunc('month', r.opened_at) = m.month
join {{ ref('problem_limits') }} l on r.problem = l.problem
where r.exclusion_reason is null
  and not r.is_duplicate
