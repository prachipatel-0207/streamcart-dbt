{% macro clean_amount(col) %}

try_cast(
    trim(
        replace(
            replace(
                {{ col }},
                '$',
                ''
            ),
            ',',
            ''
        )
    )
    as decimal(12,2)
)

{% endmacro %}