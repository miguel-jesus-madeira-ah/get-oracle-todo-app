-- =============================================================================
-- apex_postconfig.sql  (run as SYS/SYSDBA against FREEPDB1, after apexins)
-- Finishes a headless APEX install:
--   * unlocks APEX_PUBLIC_USER (ORDS uses it to serve APEX)
--   * points the image prefix at Oracle's public CDN for the installed version
--     (so CSS/JS load without hosting the /i/ static files locally)
--   * creates the INTERNAL workspace ADMIN account non-interactively
-- Idempotent-ish: wrapped so re-runs don't hard-fail.
-- =============================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ORDS connects to APEX through this account.
ALTER USER APEX_PUBLIC_USER IDENTIFIED BY oracle ACCOUNT UNLOCK;

-- Serve APEX static files (images/CSS/JS) from Oracle's CDN, matched to the
-- exact installed version, instead of a local /i/ folder.
DECLARE
  v_ver VARCHAR2(64);
BEGIN
  SELECT version_no INTO v_ver FROM apex_release;
  APEX_INSTANCE_ADMIN.SET_PARAMETER(
    'IMAGE_PREFIX', 'https://static.oracle.com/cdn/apex/' || v_ver || '/');
  DBMS_OUTPUT.PUT_LINE('IMAGE_PREFIX set for APEX ' || v_ver);
EXCEPTION
  WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('image_prefix: ' || SQLERRM);
END;
/

-- INTERNAL (instance administration) ADMIN account.
BEGIN
  APEX_UTIL.SET_SECURITY_GROUP_ID(10);   -- 10 = INTERNAL workspace
  APEX_UTIL.CREATE_USER(
    p_user_name                    => 'ADMIN',
    p_email_address                => 'admin@example.com',
    p_web_password                 => 'Welcome_1!',
    p_developer_privs              => 'ADMIN',
    p_change_password_on_first_use => 'N');
  APEX_UTIL.SET_SECURITY_GROUP_ID(NULL);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('INTERNAL ADMIN created (password Welcome_1!).');
EXCEPTION
  WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('admin: ' || SQLERRM);  -- may already exist
END;
/

EXIT
