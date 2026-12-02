{#
    Run-operation helpers:
      dbt run-operation drop_ci_schemas      (CI clean-up; needs DBT_DEV_SCHEMA=ci_<something>)
#}

{% macro drop_ci_schemas() %}
    {% set prefix = target.schema | upper %}
    {% if not prefix.startswith('CI_') %}
        {{ exceptions.raise_compiler_error("drop_ci_schemas only drops CI_* schemas, got " ~ prefix) }}
    {% endif %}
    {% set rows = run_query(
        "select schema_name from " ~ target.database ~ ".information_schema.schemata "
        ~ "where schema_name like '" ~ prefix ~ "%'"
    ) %}
    {% for row in rows %}
        {% do run_query("drop schema if exists " ~ target.database ~ "." ~ row[0] ~ " cascade") %}
        {{ log("dropped " ~ row[0], info=true) }}
    {% endfor %}
{% endmacro %}
