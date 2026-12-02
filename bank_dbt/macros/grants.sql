{# on-run-end: give reader roles USAGE on every schema this run built #}
{% macro grant_schema_usage(schemas, roles) -%}
    {%- if schemas | length == 0 -%}
        select 'no schemas built' as noop
    {%- else -%}
        {%- for schema in schemas -%}
            {%- for role in roles %}
        grant usage on schema {{ schema }} to role {{ role }};
            {%- endfor -%}
        {%- endfor -%}
    {%- endif -%}
{%- endmacro %}
