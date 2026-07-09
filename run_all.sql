-- =============================================================================
-- run_all.sql -- convenience runner. Builds the whole database: the base
-- fixture (01-06) plus the web-UI migrations (07 auth, 08 UI-support packages).
--
-- It stops at 08 on purpose: 09_web_ui.sql wires the UI into ORDS
-- (ORDS.ENABLE_SCHEMA / DEFINE_MODULE) and therefore requires ORDS to be
-- installed and running. Run it separately once ORDS is up:
--     sqlplus todo_app/todo_app@//localhost:1521/FREEPDB1 @09_web_ui.sql
--
-- Usage:  sqlplus todo_app/todo_app@//localhost:1521/FREEPDB1 @run_all.sql
-- =============================================================================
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
