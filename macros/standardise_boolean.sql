{% macro standardise_boolean(col) %}

case
    when lower(trim({{ col }}))
         in ('true','1','yes','y')
    then true
    else false
end

{% endmacro %}