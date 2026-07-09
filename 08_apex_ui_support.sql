-- =============================================================================
-- 08_apex_ui_support.sql
-- Migration: database objects the APEX UI leans on.
--
--   * TODO_TREE_ROW / TODO_TREE_TAB / FN_TODO_DESCENDANTS
--       Pipelined table function so an APEX report region can select a todo and
--       all its descendants -- reuses the same CONNECT BY as TODO_PKG.get_descendants.
--   * VW_TODO_DASHBOARD
--       Per-user open/overdue/done counts for the dashboard cards.
--   * TODO_UI_PKG
--       UI-support routines: update_todo (the form "update path"), plus small
--       helpers the APEX validations/dynamic actions call.
--
-- Run AFTER 07. Idempotent.
-- =============================================================================

SET DEFINE OFF

-- ----------------------------------------------------------------------------
-- 1) Pipelined descendants (for the Subtask page region).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TYPE todo_tree_row AS OBJECT (
  depth     NUMBER,
  id        NUMBER,
  parent_id NUMBER,
  title     VARCHAR2(200),
  status    VARCHAR2(15),
  priority  NUMBER,
  owner     VARCHAR2(50)
);
/

CREATE OR REPLACE TYPE todo_tree_tab AS TABLE OF todo_tree_row;
/

CREATE OR REPLACE FUNCTION fn_todo_descendants(p_todo_id IN NUMBER)
  RETURN todo_tree_tab PIPELINED IS
BEGIN
  FOR r IN (
    SELECT LEVEL AS depth,
           t.id,
           t.parent_id,
           t.title,
           t.status,
           t.priority,
           (SELECT u.username FROM users u WHERE u.id = t.user_id) AS owner
      FROM todos t
     START WITH t.id = p_todo_id
   CONNECT BY PRIOR t.id = t.parent_id
     ORDER SIBLINGS BY t.id
  ) LOOP
    PIPE ROW (todo_tree_row(r.depth, r.id, r.parent_id, r.title,
                            r.status, r.priority, r.owner));
  END LOOP;
  RETURN;
END fn_todo_descendants;
/
SHOW ERRORS FUNCTION fn_todo_descendants

-- ----------------------------------------------------------------------------
-- 2) Dashboard view: per-user counts including an overdue tally.
--    (vw_user_completion_stats has done/active counts but not "overdue".)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_todo_dashboard AS
SELECT u.id                                                              AS user_id,
       u.username,
       COUNT(CASE WHEN t.status IN ('OPEN','IN_PROGRESS') THEN 1 END)    AS open_count,
       COUNT(CASE WHEN t.status IN ('OPEN','IN_PROGRESS')
                   AND t.due_date IS NOT NULL
                   AND t.due_date < SYSDATE            THEN 1 END)       AS overdue_count,
       COUNT(CASE WHEN t.status = 'DONE'               THEN 1 END)       AS done_count
  FROM users u
  LEFT JOIN todos t ON t.user_id = u.id
 GROUP BY u.id, u.username;

-- ----------------------------------------------------------------------------
-- 3) UI-support package.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE TODO_UI_PKG AS

  -- The form "update path" (inserts go through TODO_PKG.add_todo instead).
  -- Deliberately a controlled UPDATE rather than raw DML in the page.
  PROCEDURE update_todo(
    p_todo_id     IN NUMBER,
    p_title       IN VARCHAR2,
    p_category_id IN NUMBER,
    p_parent_id   IN NUMBER,
    p_priority    IN NUMBER,
    p_due_date    IN DATE,
    p_description IN VARCHAR2,
    p_status      IN VARCHAR2
  );

  -- Helpers used by APEX validations / dynamic actions (these intentionally
  -- duplicate rules that also live in TODO_PKG / the triggers).
  FUNCTION active_todo_count(p_user_id IN NUMBER) RETURN NUMBER;
  FUNCTION max_active_todos RETURN NUMBER;
  FUNCTION has_open_children(p_todo_id IN NUMBER) RETURN VARCHAR2;  -- 'Y'/'N'

END TODO_UI_PKG;
/

CREATE OR REPLACE PACKAGE BODY TODO_UI_PKG AS

  PROCEDURE update_todo(
    p_todo_id     IN NUMBER,
    p_title       IN VARCHAR2,
    p_category_id IN NUMBER,
    p_parent_id   IN NUMBER,
    p_priority    IN NUMBER,
    p_due_date    IN DATE,
    p_description IN VARCHAR2,
    p_status      IN VARCHAR2
  ) IS
  BEGIN
    -- A todo cannot be its own parent (schema also enforces this).
    IF p_parent_id = p_todo_id THEN
      RAISE_APPLICATION_ERROR(-20003, 'A todo cannot be its own parent');
    END IF;

    UPDATE todos
       SET title       = p_title,
           category_id = p_category_id,
           parent_id   = p_parent_id,
           priority    = p_priority,
           due_date    = p_due_date,
           description = p_description,
           status      = p_status
     WHERE id = p_todo_id;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20001, 'Todo ' || p_todo_id || ' not found');
    END IF;
    -- NOTE: setting status to DONE here is still policed by the DB trigger
    -- trg_todos_parent_done, so an update cannot sneak past the parent rule.
  END update_todo;

  FUNCTION active_todo_count(p_user_id IN NUMBER) RETURN NUMBER IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM todos
     WHERE user_id = p_user_id
       AND status IN ('OPEN','IN_PROGRESS');
    RETURN v_cnt;
  END active_todo_count;

  FUNCTION max_active_todos RETURN NUMBER IS
    v_max NUMBER;
  BEGIN
    SELECT TO_NUMBER(setting_value) INTO v_max
      FROM todo_settings
     WHERE setting_key = 'MAX_ACTIVE_TODOS';
    RETURN v_max;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 999;
  END max_active_todos;

  FUNCTION has_open_children(p_todo_id IN NUMBER) RETURN VARCHAR2 IS
    v_cnt NUMBER;
  BEGIN
    IF p_todo_id IS NULL THEN
      RETURN 'N';
    END IF;
    SELECT COUNT(*) INTO v_cnt
      FROM todos
     WHERE parent_id = p_todo_id
       AND status <> 'DONE';
    RETURN CASE WHEN v_cnt > 0 THEN 'Y' ELSE 'N' END;
  END has_open_children;

END TODO_UI_PKG;
/

SHOW ERRORS PACKAGE TODO_UI_PKG
SHOW ERRORS PACKAGE BODY TODO_UI_PKG

PROMPT UI support objects created.
