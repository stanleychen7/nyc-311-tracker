-- The map must not silently lose a district.
select problem, council_district from {{ ref('district_summary') }}
except
select problem, council_district from {{ ref('dashboard_districts') }}
