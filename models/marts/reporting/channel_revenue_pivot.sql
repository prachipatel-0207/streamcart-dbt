select
    {{
        dbt_utils.pivot(
            column='channel',
            values=['mobile_app', 'web', 'partner_api'],
            agg='sum',
            then_value='net_amount',
            suffix='_revenue'
        )
    }}
from {{ ref('stg_orders') }}