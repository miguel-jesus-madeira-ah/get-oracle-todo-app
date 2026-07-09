SET DEFINE OFF
SET SERVEROUTPUT ON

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

CREATE OR REPLACE PACKAGE TODO_UI_AUTH AS

  FUNCTION hash_password(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN VARCHAR2;

  FUNCTION authenticate(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN BOOLEAN;

  FUNCTION is_admin(p_username IN VARCHAR2) RETURN BOOLEAN;

  FUNCTION current_user_id(p_username IN VARCHAR2) RETURN NUMBER;

  PROCEDURE set_password(p_username IN VARCHAR2, p_password IN VARCHAR2);

END TODO_UI_AUTH;
/

CREATE OR REPLACE PACKAGE BODY TODO_UI_AUTH AS

  FUNCTION hash_password(p_username IN VARCHAR2, p_password IN VARCHAR2)
    RETURN VARCHAR2 IS
    v_hash VARCHAR2(64);
  BEGIN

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
      RETURN FALSE;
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

END TODO_UI_AUTH;
/

SHOW ERRORS PACKAGE TODO_UI_AUTH
SHOW ERRORS PACKAGE BODY TODO_UI_AUTH

BEGIN
  TODO_UI_AUTH.set_password('alice', 'alice123');
  TODO_UI_AUTH.set_password('bob',   'bob123');
  TODO_UI_AUTH.set_password('carol', 'carol123');
  TODO_UI_AUTH.set_password('dave',  'dave123');
  TODO_UI_AUTH.set_password('erin',  'erin123');

  UPDATE users SET is_admin = 'Y' WHERE username IN ('alice','carol');
  UPDATE users SET is_admin = 'N' WHERE username IN ('bob','dave','erin');

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Auth migration applied; passwords/roles seeded.');
END;
/

PROMPT Auth migration complete.
