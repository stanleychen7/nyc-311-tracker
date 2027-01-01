-- Fails if more than 3% of any problem is left out for data errors.
-- The known rodent gap is planned, so it does not count here.
select problem, avg((exclusion_reason is not null)::int) as share_excluded
from {{ ref('clean_requests') }}
where exclusion_reason is distinct from 'rodent before May 2026'
group by problem
having share_excluded > 0.03
