-- =====================================================================
-- assert_no_negative_prices.sql
-- Singular test: a negative unit_price makes no business sense -- a
-- product can't cost less than $0. NULL prices are excluded from this
-- check (NULLs are a separate, already-acceptable case handled
-- elsewhere; this test is specifically about invalid NEGATIVE values).
-- A passing test returns ZERO rows.
-- =====================================================================

select *
from {{ ref('stg_orders') }}
where unit_price < 0
  and unit_price is not null