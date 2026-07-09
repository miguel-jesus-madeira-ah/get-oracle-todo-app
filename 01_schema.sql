-- =============================================================================
-- 01_schema.sql
-- Legacy-style Oracle schema for the Todo application.
--
-- Design notes (intentionally "old enterprise"):
--   * Primary keys come from SEQUENCEs, not IDENTITY columns.
--   * TODOS is self-referencing (PARENT_ID) so a todo can own child todos.
--   * A TODO_SETTINGS key/value table holds business thresholds so the rules
--     are NOT visible from the column definitions alone.
--   * TODO_AUDIT is populated by triggers, not by the application.
--
-- Target: Oracle Database 21c XE / Oracle Free.
-- =============================================================================

SET DEFINE OFF

-- ----------------------------------------------------------------------------
-- Idempotent teardown so the script can be re-run during development.
-- ----------------------------------------------------------------------------
DECLARE
  PROCEDURE drop_it(p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
  EXCEPTION
    WHEN OTHERS THEN NULL;   -- ignore "does not exist" errors
  END;
BEGIN
  drop_it('DROP TABLE todo_audit    CASCADE CONSTRAINTS');
  drop_it('DROP TABLE todos         CASCADE CONSTRAINTS');
  drop_it('DROP TABLE categories    CASCADE CONSTRAINTS');
  drop_it('DROP TABLE todo_settings CASCADE CONSTRAINTS');
  drop_it('DROP TABLE users         CASCADE CONSTRAINTS');
  drop_it('DROP SEQUENCE seq_users');
  drop_it('DROP SEQUENCE seq_categories');
  drop_it('DROP SEQUENCE seq_todos');
  drop_it('DROP SEQUENCE seq_audit');
END;
/

-- ----------------------------------------------------------------------------
-- Sequences (legacy surrogate-key generators)
-- ----------------------------------------------------------------------------
CREATE SEQUENCE seq_users      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_categories START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_todos      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_audit      START WITH 1 INCREMENT BY 1 NOCACHE;

-- ----------------------------------------------------------------------------
-- USERS
--   total_points / current_streak / last_done_date look like harmless columns,
--   but they are driven by a "gamification" rule buried in TODO_PKG.
-- ----------------------------------------------------------------------------
CREATE TABLE users (
  id             NUMBER(10)      NOT NULL,
  username       VARCHAR2(50)    NOT NULL,
  email          VARCHAR2(200),
  full_name      VARCHAR2(200),
  total_points   NUMBER(10)      DEFAULT 0  NOT NULL,
  current_streak NUMBER(6)       DEFAULT 0  NOT NULL,
  last_done_date DATE,
  is_active      CHAR(1)         DEFAULT 'Y' NOT NULL,
  created_at     TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_users        PRIMARY KEY (id),
  CONSTRAINT uq_users_uname  UNIQUE (username),
  CONSTRAINT ck_users_active CHECK (is_active IN ('Y','N'))
);

-- ----------------------------------------------------------------------------
-- CATEGORIES
-- ----------------------------------------------------------------------------
CREATE TABLE categories (
  id          NUMBER(10)   NOT NULL,
  name        VARCHAR2(60) NOT NULL,
  description VARCHAR2(400),
  created_at  TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_categories PRIMARY KEY (id),
  CONSTRAINT uq_categories_name UNIQUE (name)
);

-- ----------------------------------------------------------------------------
-- TODO_SETTINGS
--   Key/value store for business thresholds. Keeping the numbers here (instead
--   of as literals or check constraints) is what makes several rules "hidden".
--     MAX_ACTIVE_TODOS   - cap on OPEN/IN_PROGRESS todos per user
--     POINTS_PER_PRIORITY - points awarded per priority point on completion
--     STREAK_BONUS        - extra points per consecutive-day streak level
--     MAX_PRIORITY        - ceiling used when auto-escalating overdue todos
-- ----------------------------------------------------------------------------
CREATE TABLE todo_settings (
  setting_key   VARCHAR2(50)  NOT NULL,
  setting_value VARCHAR2(200) NOT NULL,
  description   VARCHAR2(400),
  CONSTRAINT pk_todo_settings PRIMARY KEY (setting_key)
);

-- ----------------------------------------------------------------------------
-- TODOS
--   Self-referencing hierarchy via PARENT_ID.
-- ----------------------------------------------------------------------------
CREATE TABLE todos (
  id           NUMBER(10)    NOT NULL,
  user_id      NUMBER(10)    NOT NULL,
  category_id  NUMBER(10),
  parent_id    NUMBER(10),
  title        VARCHAR2(200) NOT NULL,
  description  VARCHAR2(2000),
  priority     NUMBER(1)     DEFAULT 3 NOT NULL,
  status       VARCHAR2(15)  DEFAULT 'OPEN' NOT NULL,
  due_date     DATE,
  completed_at TIMESTAMP,
  created_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  updated_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_todos          PRIMARY KEY (id),
  CONSTRAINT fk_todos_user     FOREIGN KEY (user_id)     REFERENCES users (id),
  CONSTRAINT fk_todos_category FOREIGN KEY (category_id) REFERENCES categories (id),
  CONSTRAINT fk_todos_parent   FOREIGN KEY (parent_id)   REFERENCES todos (id),
  CONSTRAINT ck_todos_priority CHECK (priority BETWEEN 1 AND 5),
  CONSTRAINT ck_todos_status   CHECK (status IN ('OPEN','IN_PROGRESS','DONE','CANCELLED')),
  CONSTRAINT ck_todos_no_self  CHECK (parent_id IS NULL OR parent_id <> id)
);

-- ----------------------------------------------------------------------------
-- TODO_AUDIT
--   Column-level change log written by the AFTER trigger on TODOS.
--   No FK to TODOS on purpose: audit rows must survive row deletion.
-- ----------------------------------------------------------------------------
CREATE TABLE todo_audit (
  id          NUMBER(12)    NOT NULL,
  todo_id     NUMBER(10)    NOT NULL,
  action      VARCHAR2(10)  NOT NULL,
  column_name VARCHAR2(30),
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  changed_by  VARCHAR2(128) NOT NULL,
  changed_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_todo_audit PRIMARY KEY (id),
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

-- ----------------------------------------------------------------------------
-- Indexes to support the FK lookups and the common filters/hierarchy walks.
-- ----------------------------------------------------------------------------
CREATE INDEX ix_todos_user     ON todos (user_id);
CREATE INDEX ix_todos_category ON todos (category_id);
CREATE INDEX ix_todos_parent   ON todos (parent_id);
CREATE INDEX ix_todos_status   ON todos (status);
CREATE INDEX ix_todos_due      ON todos (due_date);
CREATE INDEX ix_audit_todo     ON todo_audit (todo_id);

PROMPT Schema created.
