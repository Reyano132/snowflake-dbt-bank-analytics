{#
    Decoding helpers for the Berka source formats. Kept as macros so the rules live in one
    place and are covered by the unit tests in models/staging/berka/_berka__unit_tests.yml.
#}

{# Source dates are YYMMDD strings, e.g. '930705' -> 1993-07-05. All dates are 19xx. #}
{% macro berka_date(column_name) -%}
    try_to_date('19' || lpad(trim({{ column_name }}), 6, '0'), 'YYYYMMDD')
{%- endmacro %}


{#
    birth_number is YYMMDD for men and YY(MM+50)DD for women.
      '706213' -> female, born 1970-12-13
      '450204' -> male,   born 1945-02-04
#}
{% macro birth_number_gender(column_name) -%}
    case
        when try_to_number(substr(lpad(trim({{ column_name }}), 6, '0'), 3, 2)) > 50 then 'F'
        else 'M'
    end
{%- endmacro %}


{% macro birth_number_date(column_name) -%}
    {%- set bn = "lpad(trim(" ~ column_name ~ "), 6, '0')" -%}
    try_to_date(
        '19' || substr({{ bn }}, 1, 2)
        || lpad(to_varchar(mod(try_to_number(substr({{ bn }}, 3, 2)), 50)), 2, '0')
        || substr({{ bn }}, 5, 2),
        'YYYYMMDD'
    )
{%- endmacro %}


{# Whole months between two dates, used for tenure and loan age #}
{% macro months_between_dates(start_date, end_date) -%}
    datediff('month', {{ start_date }}, {{ end_date }})
{%- endmacro %}
