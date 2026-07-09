SET ECHO ON
SET FEEDBACK ON

@@01_schema.sql
@@02_package.sql
@@03_triggers.sql
@@04_views.sql
@@05_seed.sql
@@06_demo.sql
@@07_auth_migration.sql
@@08_ui_support.sql

PROMPT All scripts executed (01-08). Run 09_web_ui.sql separately once ORDS is up.
