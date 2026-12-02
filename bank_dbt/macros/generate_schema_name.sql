{#
    Override of dbt's built-in schema naming: every custom schema is prefixed with the
    developer's own schema, so each developer (and each CI run) gets an isolated sandbox.
        +schema: marts   with DBT_DEV_SCHEMA=dbt_dev   ->  BANK_ANALYTICS_DEV.DBT_DEV_MARTS
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- set default_schema = target.schema -%}
    {%- if custom_schema_name is none -%}
        {{ default_schema }}
    {%- else -%}
        {{ default_schema }}_{{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
