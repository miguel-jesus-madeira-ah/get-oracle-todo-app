-- =============================================================================
-- create_schema_user.sql  (run as SYSTEM/SYS against the pluggable database)
-- Creates the TODO_APP schema with exactly the privileges the fixture needs.
-- Idempotent: safe to re-run.
-- =============================================================================
SET DEFINE OFF

DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'TODO_APP';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE
      'CREATE USER todo_app IDENTIFIED BY todo_app ' ||
      'DEFAULT TABLESPACE users QUOTA UNLIMITED ON users';
  END IF;
END;
/

-- CONNECT -> CREATE SESSION; RESOURCE -> tables/sequences/triggers/procedures;
-- CREATE VIEW is NOT in RESOURCE, so grant it explicitly.
GRANT CONNECT, RESOURCE, CREATE VIEW TO todo_app;

EXIT
