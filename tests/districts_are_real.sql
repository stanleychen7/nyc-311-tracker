-- New York has 51 council districts. Any other number is an error.
select unique_key, council_district
from {{ ref('clean_requests') }}
where council_district not between 1 and 51
