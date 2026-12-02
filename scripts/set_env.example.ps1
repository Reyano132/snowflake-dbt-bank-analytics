# Copy to scripts/set_env.ps1 (gitignored), fill in, then load it in every new shell:
#     . .\scripts\set_env.ps1
# bank_dbt/profiles.yml reads these. No secrets are stored in the repo.

$env:SNOWFLAKE_ACCOUNT = "<orgname>-<accountname>"          # Snowsight > Account > View account details
$env:SNOWFLAKE_USER = "<your_snowflake_user>"
$env:SNOWFLAKE_PRIVATE_KEY_PATH = "$HOME\.snowflake\keys\rsa_key.p8"
$env:SNOWFLAKE_PRIVATE_KEY_PASSPHRASE = ""                  # empty if the key is unencrypted
$env:DBT_DEV_SCHEMA = "dbt_dev"                             # your personal dev schema prefix

$env:DBT_PROFILES_DIR = (Resolve-Path "$PSScriptRoot\..\bank_dbt").Path
