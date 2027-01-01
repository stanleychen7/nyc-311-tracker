-- The monthly table must account for every measured request exactly once.
with a as (select count(*) as n, sum(on_time::int) as k from {{ ref('measured_requests') }}),
     b as (select sum(requests) as n, sum(answered_on_time) as k from {{ ref('district_month') }})
select * from a cross join b where a.n <> b.n or a.k <> b.k
