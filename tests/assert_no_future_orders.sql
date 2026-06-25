-- =====================================================================
-- assert_no_future_orders.sql
-- Singular test: a future-dated order_date is a data quality bug --
-- you can't place an order on a date that hasn't happened yet. A
-- passing test returns ZERO rows; dbt fails this test if the query
-- below returns any rows at all.
-- =====================================================================

select *
from {{ ref('stg_orders') }}
where order_date > current_date()