{#
    A small observability layer: every dbt invocation writes one row per node it executed
    into <database>.<audit schema>.DBT_RUN_LOG. Query it to see slow models over time:

      select node_id, avg(execution_seconds) from bank_analytics_dev.dbt_dev_audit.dbt_run_log
      group by 1 order by 2 desc;
#}

{% macro audit_relation() -%}
    {{ target.database }}.{{ generate_schema_name('audit', none) | trim }}.dbt_run_log
{%- endmacro %}


{% macro create_audit_table() -%}
    {%- if execute -%}
        {% do run_query("create schema if not exists " ~ target.database ~ "." ~ (generate_schema_name('audit', none) | trim)) %}
    {%- endif -%}
    create table if not exists {{ audit_relation() }} (
        invocation_id      varchar,
        run_started_at     timestamp_tz,
        command            varchar,
        target_name        varchar,
        node_id            varchar,
        resource_type      varchar,
        status             varchar,
        execution_seconds  float,
        rows_affected      number,
        message            varchar,
        logged_at          timestamp_ltz default current_timestamp()
    )
{%- endmacro %}


{% macro log_run_results(results) -%}
    {%- if execute and results | length > 0 and flags.WHICH in ['run', 'build', 'seed', 'snapshot', 'test'] -%}
        insert into {{ audit_relation() }}
            (invocation_id, run_started_at, command, target_name, node_id, resource_type,
             status, execution_seconds, rows_affected, message)
        values
        {%- for res in results %}
            {%- set rows = res.adapter_response.get('rows_affected') if res.adapter_response else none %}
            (
                '{{ invocation_id }}',
                '{{ run_started_at }}',
                '{{ flags.WHICH }}',
                '{{ target.name }}',
                '{{ res.node.unique_id }}',
                '{{ res.node.resource_type }}',
                '{{ res.status }}',
                {{ res.execution_time | round(3) }},
                {{ rows if rows is not none else 'null' }},
                '{{ (res.message or '') | replace("'", "''") | replace("\\", "\\\\") | truncate(500, True, '') }}'
            ){{ "," if not loop.last }}
        {%- endfor %}
    {%- else -%}
        select 'nothing to log' as noop
    {%- endif -%}
{%- endmacro %}
