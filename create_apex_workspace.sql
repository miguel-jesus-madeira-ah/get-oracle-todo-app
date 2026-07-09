-- =============================================================================
-- create_apex_workspace.sql  (run as SYS/SYSDBA against the XEPDB1 PDB)
-- Best-effort: creates an APEX workspace "TODO" mapped to the TODO_APP schema
-- and a workspace developer, so you can log straight into App Builder and
-- assemble the app (see APEX_BUILD_SPEC.md).
--
-- Requires APEX to already be installed (the ORDS container does this on first
-- boot). Every step is wrapped so a re-run / partial state never hard-fails.
-- =============================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  APEX_INSTANCE_ADMIN.ADD_WORKSPACE(
    p_workspace_id   => NULL,
    p_workspace      => 'TODO',
    p_primary_schema => 'TODO_APP');
  DBMS_OUTPUT.PUT_LINE('Workspace TODO created (schema TODO_APP).');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('add_workspace: ' || SQLERRM);  -- likely already exists
END;
/

BEGIN
  APEX_UTIL.SET_WORKSPACE('TODO');
  APEX_UTIL.CREATE_USER(
    p_user_name                    => 'DEV',
    p_web_password                 => 'Todo_dev1!',
    p_developer_privs              => 'ADMIN',
    p_email_address                => 'dev@example.com',
    p_default_schema               => 'TODO_APP',
    p_change_password_on_first_use => 'N',
    p_allow_app_building_yn        => 'Y');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Workspace developer DEV created (password Todo_dev1!).');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('create_user: ' || SQLERRM);  -- likely already exists
END;
/

EXIT
