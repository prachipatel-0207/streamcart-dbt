{% test valid_currency(model, column_name) %}

select *
from {{ model }}
where {{ column_name }} not in ('INR', 'USD', 'GBP', 'AED', 'EUR')

{% endtest %}