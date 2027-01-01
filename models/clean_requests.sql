-- One row per request, with readable names and a reason for any row we leave out.
-- Nothing is deleted: filter on "exclusion_reason is null" to get usable rows.

with typed as (

    select
        unique_key,
        cast(created_date as timestamp) as opened_at,
        cast(closed_date as timestamp) as closed_at,
        -- The city uses both "HEAT/HOT WATER" and "Heat/Hot Water".
        case upper(complaint_type)
            when 'HEAT/HOT WATER' then 'Heat and hot water'
            when 'MISSED COLLECTION' then 'Missed trash'
            when 'DAMAGED TREE' then 'Damaged tree'
            when 'RODENT' then 'Rodent'
        end as problem,
        agency,
        lower(descriptor) as problem_detail,
        borough,
        try_cast(council_district as integer) as council_district,
        coalesce(resolution_description, '') as resolution
    from {{ source('city', 'raw_requests') }}

)

select
    unique_key,
    problem,
    problem_detail,
    agency,
    borough,
    council_district,
    opened_at,
    closed_at,
    date_diff('second', opened_at, closed_at) / 86400.0 as days_to_close,

    -- Someone had already reported the same problem at the same place.
    resolution ilike '%duplicate of%'
        or resolution ilike '%received an earlier complaint%'
        or resolution ilike '%open service request already exists%'
        as is_duplicate,

    -- Parks closed the request by scheduling the work, not by doing it.
    resolution ilike '%created a work order%' as closed_by_work_order,

    case
        when closed_at < opened_at then 'closed before opened'
        -- Until April 2026 most rodent inspections were stamped as opened and
        -- closed in the same second, so their real closing time is unknown.
        when problem = 'Rodent' and opened_at < '2026-05-01' then 'rodent before May 2026'
        when closed_at = opened_at then 'opened and closed in same second'
        when council_district is null then 'no council district'
    end as exclusion_reason

from typed
