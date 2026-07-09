-- =============================================================================
-- 07_apex_auth_migration.sql
-- Migration: add authentication support to the EXISTING schema for the APEX UI.
--
-- Adds only what the UI needs:
--   * USERS.PASSWORD_HASH  - salted SHA-256 hash (hex) for custom auth
--   * USERS.IS_ADMIN       - simple role flag gating the admin pages
--   * TODO_UI_AUTH         - package used by the APEX authentication and
--                            authorization schemes
--
-- Run AFTER the base scripts (01..06). Idempotent: re-running is safe.
--
-- NOTE ON HASHING: this uses STANDARD_HASH(...,'SHA256') with a per-user salt.
-- It is deliberately simple/legacy (no PBKDF2/bcrypt, no work factor) so the
-- modernization exercise has something to flag.
-- =============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

-- ----------------------------------------------------------------------------
-- 1) Schema changes (guarded so the script can be re-run).
-- ----------------------------------------------------------------------------
DECLARE
  PROCEDURE add_col_if_missing(p_col IN VARCHAR2, p_ddl IN VARCHAR2) IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM user_tab_columns
     WHERE table_name = 'USERS' AND column_name = p_col;
    IF v_cnt = 0 THEN
      EXECUTE IMMEDIATE p_ddl;
    END IF;
  END;
BEGIN
  add_col_if_missing('PASSWORD_HASH',
    'ALTER TABLE users ADD (password_hash VARCHAR2(64))');
  add_col_if_missing('IS_ADMIN',
    'ALTER TABLE users ADD (is_admin CHAR(1) DEFAULT ''N'' NOT NULL)');
END;
/

-- Add the CHECK constraint only if it does not already exist.
DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt
    FROM user_constraints
   WHERE constraint_name = 'CK_USERS_ADMIN';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE
      'ALTER TABLE users ADD CONSTRAINT ck_users_admin CHECK (is_admin IN (''Y'',''N''))';
  END IF;
END;
/

-- ----------------------------------------------------------------------------
-- 2) Authentication / authorization package.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE TODO_UI_AUTH AS

  -- Hash a plaintext password for a given user (username acts as the salt).
  FUNCTION hash_password(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN VARCHAR2;

  -- APEX custom authentication scheme calls this (returns TRUE on success).
  FUNCTION authenticate(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN BOOLEAN;

  -- APEX authorization scheme "Admin Role" uses this.
  FUNCTION is_admin(p_username IN VARCHAR2) RETURN BOOLEAN;

  -- Resolve a username to its USERS.ID (used to populate an application item).
  FUNCTION current_user_id(p_username IN VARCHAR2) RETURN NUMBER;

  -- Set/reset a user's password (used by the seed block below and admin tools).
  PROCEDURE set_password(p_username IN VARCHAR2, p_password IN VARCHAR2);

  -- APEX "Post-Authentication Procedure": stash user id + admin flag into
  -- application items so pages/authorizations can read them cheaply.
  PROCEDURE post_login;

END TODO_UI_AUTH;
/

CREATE OR REPLACE PACKAGE BODY TODO_UI_AUTH AS

  FUNCTION hash_password(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN VARCHAR2 IS
    v_hash VARCHAR2(64);
  BEGIN
    -- STANDARD_HASH is a SQL function; call it via dual for portability.
    SELECT RAWTOHEX(
             STANDARD_HASH(UPPER(p_username) || ':' || p_password, 'SHA256'))
      INTO v_hash
      FROM dual;
    RETURN v_hash;
  END hash_password;

  FUNCTION authenticate(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN BOOLEAN IS
    v_stored VARCHAR2(64);
  BEGIN
    SELECT password_hash
      INTO v_stored
      FROM users
     WHERE UPPER(username) = UPPER(p_username)
       AND is_active = 'Y';

    RETURN v_stored IS NOT NULL
       AND v_stored = hash_password(p_username, p_password);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN FALSE;      -- unknown or inactive user
  END authenticate;

  FUNCTION is_admin(p_username IN VARCHAR2) RETURN BOOLEAN IS
    v_flag users.is_admin%TYPE;
  BEGIN
    SELECT is_admin INTO v_flag
      FROM users
     WHERE UPPER(username) = UPPER(p_username);
    RETURN v_flag = 'Y';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN FALSE;
  END is_admin;

  FUNCTION current_user_id(p_username IN VARCHAR2) RETURN NUMBER IS
    v_id users.id%TYPE;
  BEGIN
    SELECT id INTO v_id
      FROM users
     WHERE UPPER(username) = UPPER(p_username);
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END current_user_id;

  PROCEDURE set_password(p_username IN VARCHAR2, p_password IN VARCHAR2) IS
  BEGIN
    UPDATE users
       SET password_hash = hash_password(p_username, p_password)
     WHERE UPPER(username) = UPPER(p_username);
  END set_password;

  PROCEDURE post_login IS
    v_user VARCHAR2(128) := APEX_APPLICATION.G_USER;
  BEGIN
    -- Populate application items (created in the APEX app; see build spec).
    APEX_UTIL.SET_SESSION_STATE('G_USERNAME', v_user);
    APEX_UTIL.SET_SESSION_STATE('G_USER_ID', current_user_id(v_user));
    APEX_UTIL.SET_SESSION_STATE('G_IS_ADMIN',
      CASE WHEN is_admin(v_user) THEN 'Y' ELSE 'N' END);
  END post_login;

END TODO_UI_AUTH;
/

SHOW ERRORS PACKAGE TODO_UI_AUTH
SHOW ERRORS PACKAGE BODY TODO_UI_AUTH

-- ----------------------------------------------------------------------------
-- 3) Seed credentials + roles for the existing demo users.
--    (Plaintext passwords are documented in README_APEX.md.)
-- ----------------------------------------------------------------------------
BEGIN
  TODO_UI_AUTH.set_password('alice', 'alice123');
  TODO_UI_AUTH.set_password('bob',   'bob123');
  TODO_UI_AUTH.set_password('carol', 'carol123');
  TODO_UI_AUTH.set_password('dave',  'dave123');
  TODO_UI_AUTH.set_password('erin',  'erin123');

  -- alice and carol are administrators (can see Categories + Audit).
  UPDATE users SET is_admin = 'Y' WHERE username IN ('alice','carol');
  UPDATE users SET is_admin = 'N' WHERE username IN ('bob','dave','erin');

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Auth migration applied; passwords/roles seeded.');
END;
/

PROMPT Auth migration complete.
