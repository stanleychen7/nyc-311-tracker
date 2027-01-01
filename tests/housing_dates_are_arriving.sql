-- Fails if over 2% of measured heat requests still look open.
-- That would mean the housing department's records stopped filling the gap.
select avg(still_open::int) as share_open
from {{ ref('measured_requests') }}
where problem = 'Heat and hot water'
having share_open > 0.02
