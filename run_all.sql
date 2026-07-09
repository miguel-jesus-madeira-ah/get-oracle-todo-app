-- =============================================================================
-- run_all.sql -- convenience runner. Executes every script in order.
-- Usage:  sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @run_all.sql
-- =============================================================================
SET ECHO ON
SET FEEDBACK ON

@@01_schema.sql
@@02_package.sql
@@03_triggers.sql
@@04_views.sql
@@05_seed.sql
@@06_demo.sql

PROMPT All scripts executed.
