-- Catches a repeat of the rodent problem: closing times that are not real.
-- Fails if over 5% of a problem's requests in any month close the second they open.
select problem, date_trunc('month', opened_at) as month,
       avg((closed_at = opened_at)::int) as share_same_second
from {{ ref('clean_requests') }}
where closed_at is not null
  and exclusion_reason is distinct from 'rodent before May 2026'
group by all
having share_same_second > 0.05
