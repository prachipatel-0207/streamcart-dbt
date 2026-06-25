-- =====================================================================
-- assert_discount_capped.sql
-- Singular test: stg_orders' cleaning rules explicitly cap discount_pct
-- at 60 -- any raw value above 60 should have been converted to NULL
-- during staging. This test verifies that cap actually held: if any
-- row in stg_orders still shows a discount_pct greater than 60, the
-- staging logic has a bug. A passing test returns ZERO rows.
-- =====================================================================

select *
from {{ ref('stg_orders') }}
where discount_pct > 60
  and discount_pct is not null