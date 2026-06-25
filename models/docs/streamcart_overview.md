{% docs streamcart_pipeline %}

# StreamCart dbt Pipeline

## Layers: Staging → Intermediate → Marts

- **Staging** (`models/staging/`): parses raw JSON from `raw_streamcart`,
  deduplicates, flattens, and applies all cleaning rules. Materialized
  as views (and one incremental table, `stg_orders`).
- **Intermediate** (`models/intermediate/`): joins and aggregates
  staging models into reusable building blocks. Materialized as
  ephemeral CTEs -- nothing here exists as a queryable object in the
  warehouse.
- **Marts** (`models/marts/core/` and `models/marts/reporting/`): final,
  business-facing tables built for BI tools and analysts. Materialized
  as tables (and one incremental table, `fct_orders`).

## Owner: Data Engineering

{% enddocs %}