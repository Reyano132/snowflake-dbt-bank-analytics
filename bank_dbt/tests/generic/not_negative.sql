{#
    Custom generic test, used in YAML like a built-in:  data_tests: [not_negative]
    Passes when the query returns zero rows.
#}
{% test not_negative(model, column_name) %}

select {{ column_name }}
from {{ model }}
where {{ column_name }} < 0

{% endtest %}
