-- =====================================================================
-- stg_orders.sql
-- Grain: one row per ORDER LINE ITEM (after flattening the items array)
-- Source: raw_streamcart.raw_orders (data stored as raw STRING text)
--
-- Materialization: INCREMENTAL (overrides the folder-level "view"
-- default set in dbt_project.yml for staging/ -- a model-level config()
-- block always takes precedence over the project-wide default). On
-- every run after the first, dbt only processes rows where _loaded_at
-- is newer than what's already in the table, then MERGEs them in --
-- dramatically cheaper than rebuilding the whole view/table from
-- scratch on every run once the raw data grows large.
--
-- NOTE on unique_key: the assignment spec says unique_key='event_id',
-- but this model's actual grain is one row per ORDER LINE ITEM (after
-- the items array is flattened) -- a single event_id legitimately
-- produces multiple output rows whenever an order has more than one
-- line item. Using a plain unique_key='event_id' would make Snowflake's
-- MERGE error out ("multiple rows matched the target row") on every
-- multi-item order, since MERGE requires the key to uniquely identify
-- at most one row per match. The composite key ['event_id','product_id']
-- correctly identifies this model's true grain (one row per event +
-- line item), while still incorporating event_id as the spec intended.
-- =====================================================================



with

-- ---------------------------------------------------------------------
-- STEP 1: Parse the raw JSON string into a queryable VARIANT.
-- We do this once in its own CTE so every downstream step works with
-- structured data instead of repeating PARSE_JSON(data) everywhere.
--
-- J3 (Date Filter Variable): if the person running dbt passes
-- --vars '{lookback_days: 30}', this adds a WHERE clause restricting
-- to only rows loaded in the last N days. Useful for fast incremental
-- testing/debugging without reprocessing the entire history. The
-- conditional block below is evaluated entirely at COMPILE TIME -- if
-- no lookback_days var is passed, the WHERE clause is omitted from the
-- compiled SQL entirely (not just skipped at runtime).
--
-- INCREMENTAL GUARD: is_incremental() is TRUE only when this model
-- already exists as a table in the warehouse AND we are not running
-- with --full-refresh. On that path, we add a second condition
-- restricting to rows loaded after the latest _loaded_at already
-- present in the table -- so only genuinely new raw rows get
-- processed and merged in. Both conditions are combined with AND
-- inside a single WHERE clause (you cannot have two separate WHERE
-- clauses in one SELECT), and each is independently optional: with no
-- lookback_days var and not yet incremental (first run, or
-- --full-refresh), this whole WHERE clause is omitted entirely.
-- ---------------------------------------------------------------------


source as (

    select
        parse_json(raw.data) as parsed,
        raw._loaded_at,
        raw._source
    from {{ source('raw_streamcart', 'raw_orders') }} as raw
    

    

),

-- ---------------------------------------------------------------------
-- STEP 2: Deduplicate on event_id, keeping the row with the latest
-- _loaded_at. This happens at the ORDER grain (one row per event_id,
-- whole JSON payload still intact, items array not yet flattened) --
-- exactly matching the assignment's PARTITION BY event_id instruction.
-- Doing this BEFORE flattening means there's no ambiguity: each
-- event_id appears at most once going into the next step, so the
-- items array flatten afterward can never re-introduce duplicate rows
-- per event.
-- ---------------------------------------------------------------------
deduped_orders as (

    select
        parsed,
        _loaded_at,
        _source,
        row_number() over (
            partition by parsed:event_id::string
            order by _loaded_at desc
        ) as rn
    from source

),

-- ---------------------------------------------------------------------
-- STEP 3: Keep only the latest version of each event, then exclude
-- test events. Filtering on is_test_event here (still at the order
-- grain, before flattening) means we only flatten items for events we
-- actually intend to keep -- slightly cheaper and clearer than
-- flattening everything and filtering after.
-- ---------------------------------------------------------------------
filtered_orders as (

    select
        parsed,
        _loaded_at,
        _source
    from deduped_orders
    where rn = 1
      and parsed:metadata:is_test_event::string != 'true'

),

-- ---------------------------------------------------------------------
-- STEP 4: Flatten the items array. LATERAL FLATTEN explodes the
-- order:items array so each element becomes its own row, while every
-- other field on the order is duplicated across all of that order's
-- line items. This is exactly the "one row per order line item" grain
-- the assignment specifies. Since deduplication already happened in
-- Step 2, every event_id here is guaranteed unique -- flattening can
-- only ever produce multiple rows per event_id because of genuine
-- multiple line items, never because of a leftover duplicate event.
-- ---------------------------------------------------------------------
flattened as (

    select
        filtered_orders.parsed,
        filtered_orders._loaded_at,
        filtered_orders._source,
        item.value as item
    from filtered_orders,
         lateral flatten(input => filtered_orders.parsed:order:items) as item

),

-- ---------------------------------------------------------------------
-- STEP 5: Extract every field per the cleaning rules table. Each
-- transformation below corresponds 1:1 to a row in the "stg_orders --
-- Cleaning Rules" table from the assignment.
-- ---------------------------------------------------------------------
extracted as (

    select
        -- event_id: TRIM(). Deduplication already happened in Step 2,
        -- before flattening, so this is guaranteed unique per row here.
        trim(parsed:event_id::string) as event_id,

        -- event_type: LOWER(TRIM()) -> order_placed, order_cancelled, etc.
        lower(trim(parsed:event_type::string)) as event_type,

        -- occurred_at: parse 'DD/MM/YYYY HH:MI:SS' string -> TIMESTAMP
        to_timestamp(parsed:occurred_at::string, 'DD/MM/YYYY HH24:MI:SS') as occurred_at,

        -- customer_id: TRIM() removes the leading/trailing spaces in raw data
        trim(parsed:customer:id::string) as customer_id,

        -- J1 (PII Masking): in any non-prod target (dev, ci, etc.), mask
        -- customer_name and email so real PII never lands in a developer's
        -- local schema or a CI run. In prod, show real values. target.name
        -- is resolved at COMPILE TIME from whichever target you pass via
        -- `dbt run --target <name>` (or your default target in profiles.yml)
        -- -- so the compiled SQL is literally different per environment,
        -- not just conditionally branching at query time.
        
        -- non-prod: mask customer_name using the (already-trimmed) customer_id
        'Customer_' || trim(parsed:customer:id::string) as customer_name,

        -- non-prod: mask email with its MD5 hash instead of the real address
        md5(lower(trim(parsed:customer:email::string))) as email,
        

        -- phone: strip all non-numeric characters, keep LAST 10 digits
        right(
            regexp_replace(parsed:customer:phone::string, '[^0-9]', ''),
            10
        ) as phone,

        -- customer_tier: INITCAP(LOWER()), map NULL -> 'Standard'
        coalesce(
            initcap(lower(parsed:customer:tier::string)),
            'Standard'
        ) as customer_tier,

        -- city: INITCAP(LOWER())
        initcap(lower(parsed:customer:address:city::string)) as city,

        -- country_code: UPPER(TRIM())
        upper(trim(parsed:customer:address:country::string)) as country_code,

        -- order_id: TRIM()
        trim(parsed:order:order_id::string) as order_id,

        -- channel: LOWER(REPLACE(val,' ','_')) -> mobile_app, web, partner_api
        lower(replace(parsed:order:channel::string, ' ', '_')) as channel,

        -- order_date: already YYYY-MM-DD, but using parse_date_flexible()
        -- defensively in case a slash-separated date ever appears.
        

    case
        when parsed:order:placed_at::string like '__/__/____'
            then to_date(parsed:order:placed_at::string, 'DD/MM/YYYY')
        else
            to_date(parsed:order:placed_at::string, 'YYYY-MM-DD')
    end

 as order_date,

        -- currency_code: UPPER(TRIM())
        upper(trim(parsed:order:currency::string)) as currency_code,

        -- order_total: clean_amount() strips '$' and ',', trims, casts to DECIMAL(12,2)
        

    try_cast(
        trim(
            replace(
                replace(parsed:order:total_amount::string, '$', ''),
                ',',
                ''
            )
        ) as decimal(12,2)
    )

 as order_total,

        -- product_id: from each flattened item element
        item:product_id::string as product_id,

        -- quantity: CAST to INTEGER, NULL and '0' both become NULL
        case
            when item:qty::string is null then null
            when item:qty::string = '0' then null
            else try_cast(item:qty::string as integer)
        end as quantity,

        -- unit_price: clean_amount() strips '$', trims, casts to DECIMAL(12,2)
        -- (Task 3 applies this macro here; note this widens precision from
        -- the Task 2 spec's DECIMAL(10,2) to DECIMAL(12,2) -- a safe widening,
        -- since DECIMAL(12,2) can hold every value DECIMAL(10,2) can with no
        -- loss of data, just more headroom.)
        

    try_cast(
        trim(
            replace(
                replace(item:unit_price::string, '$', ''),
                ',',
                ''
            )
        ) as decimal(12,2)
    )

 as unit_price,

        -- discount_pct: CAST to FLOAT, cap at 60 -- anything above becomes NULL
        case
            when try_cast(item:discount_pct::string as float) > 60 then null
            else try_cast(item:discount_pct::string as float)
        end as discount_pct,

        -- payment_method: LOWER(REPLACE(val,' ','_')) -> credit_card, debit_card, upi, cod
        lower(replace(parsed:order:payment:method::string, ' ', '_')) as payment_method,

        -- payment_status: LOWER()
        lower(parsed:order:payment:status::string) as payment_status

    from flattened

)

-- ---------------------------------------------------------------------
-- STEP 6: Final selection -- compute derived columns and output exactly
-- the column list the assignment specifies. No further dedup needed
-- here since deduplication already happened in Step 2, before flattening.
-- ---------------------------------------------------------------------
select
    event_id,
    event_type,
    occurred_at,
    customer_id,
    customer_name,
    email,
    phone,
    customer_tier,
    city,
    country_code,
    order_id,
    channel,
    order_date,
    currency_code,
    order_total,
    product_id,
    quantity,
    unit_price,
    discount_pct,
    payment_method,
    payment_status,

    -- gross_amount: derived = quantity * unit_price
    quantity * unit_price as gross_amount,

    -- net_amount: safe_net_amount() = gross * (1 - COALESCE(disc,0)/100)
    

    quantity * unit_price * (1 - coalesce(discount_pct, 0) / 100)

 as net_amount

from extracted