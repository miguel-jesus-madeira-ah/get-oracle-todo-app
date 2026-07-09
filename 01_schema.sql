SET DEFINE OFF

DECLARE
  PROCEDURE drop_it(p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
  EXCEPTION
    WHEN OTHERS THEN NULL;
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

CREATE SEQUENCE seq_users      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_categories START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_todos      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_audit      START WITH 1 INCREMENT BY 1 NOCACHE;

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

CREATE TABLE categories (
  id          NUMBER(10)   NOT NULL,
  name        VARCHAR2(60) NOT NULL,
  description VARCHAR2(400),
  created_at  TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_categories PRIMARY KEY (id),
  CONSTRAINT uq_categories_name UNIQUE (name)
);

CREATE TABLE todo_settings (
  setting_key   VARCHAR2(50)  NOT NULL,
  setting_value VARCHAR2(200) NOT NULL,
  description   VARCHAR2(400),
  CONSTRAINT pk_todo_settings PRIMARY KEY (setting_key)
);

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

CREATE INDEX ix_todos_user     ON todos (user_id);
CREATE INDEX ix_todos_category ON todos (category_id);
CREATE INDEX ix_todos_parent   ON todos (parent_id);
CREATE INDEX ix_todos_status   ON todos (status);
CREATE INDEX ix_todos_due      ON todos (due_date);
CREATE INDEX ix_audit_todo     ON todo_audit (todo_id);

PROMPT Schema created.
