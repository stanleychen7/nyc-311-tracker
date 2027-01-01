-- One row per request, with readable names and a reason for any row we leave out.
-- Nothing is deleted: filter on "exclusion_reason is null" to get usable rows.

with housing as (

    -- One heat request can cover several problems. It counts as closed only
    -- when every one of them is closed, at the time the last one was.
    select
        unique_key,
        max(cast(problem_status_date as timestamp)) as housing_closed_at
    from {{ source('city', 'raw_housing') }}
    where unique_key is not null
    group by unique_key
    having bool_and(coalesce(problem_status = 'CLOSE', false))

),

typed as (

    select
        r.unique_key,
        cast(r.created_date as timestamp) as opened_at,
        cast(r.closed_date as timestamp) as city_closed_at,
        cast(r.resolution_action_updated_date as timestamp) as last_update_at,
        h.housing_closed_at,
        -- The city uses both "HEAT/HOT WATER" and "Heat/Hot Water".
        case upper(r.complaint_type)
            when 'HEAT/HOT WATER' then 'Heat and hot water'
            when 'MISSED COLLECTION' then 'Missed trash'
            when 'DAMAGED TREE' then 'Damaged tree'
            when 'RODENT' then 'Rodent'
        end as problem,
        r.agency,
        lower(r.descriptor) as problem_detail,
        r.borough,
        try_cast(r.council_district as integer) as council_district,
        coalesce(r.resolution_description, '') as resolution
    from {{ source('city', 'raw_requests') }} r
    left join housing h on r.unique_key = h.unique_key

),

dated as (

    select
        *,
        -- Use the housing department's date only where 311 has none.
        coalesce(
            city_closed_at,
            case when problem = 'Heat and hot water' then housing_closed_at end
        ) as closed_at,
        -- Parks answers many requests by scheduling the work.
        problem = 'Damaged tree' and resolution ilike '%created a work order%'
            as has_work_order
    from typed

),

answered as (

    select
        *,
        -- A scheduled work order is an answer, even while the request stays open.
        coalesce(closed_at, case when has_work_order then last_update_at end) as answered_at
    from dated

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
    answered_at,
    date_diff('second', opened_at, answered_at) / 86400.0 as days_to_answer,
    city_closed_at is null and closed_at is not null as closed_per_housing,
    has_work_order,

    -- Someone had already reported the same problem at the same place.
    resolution ilike '%duplicate of%'
        or resolution ilike '%received an earlier complaint%'
        or resolution ilike '%open service request already exists%'
        as is_duplicate,

    case
        when answered_at < opened_at then 'answered before opened'
        -- Until April 2026 most rodent inspections were stamped as opened and
        -- closed in the same second, so their real closing time is unknown.
        when problem = 'Rodent' and opened_at < '2026-05-01' then 'rodent before May 2026'
        when answered_at = opened_at then 'opened and answered in same second'
        when council_district is null then 'no council district'
    end as exclusion_reason

from answered
