-- =============================================================================
-- 03_triggers.sql
-- Triggers on TODOS. This is where a chunk of business logic "hides" -- exactly
-- the kind of thing a migration tool must discover by reading trigger bodies.
--
--   trg_todos_biu          BEFORE INSERT/UPDATE : surrogate key + timestamps
--   trg_todos_audit        AFTER  INSERT/UPDATE/DELETE : column-level audit log
--   trg_todos_parent_done  COMPOUND : DB-level enforcement of the parent/child
--                          completion rule (mirrors TODO_PKG.complete_todo)
--
-- Depends on TODO_PKG (audit trigger calls TODO_PKG.current_app_user), so this
-- must run after 02_package.sql.
-- =============================================================================

SET DEFINE OFF

-- ----------------------------------------------------------------------------
-- 1) Maintain the surrogate key and created_at/updated_at automatically.
--    Assigning the id from the sequence here means plain INSERTs (e.g. seed
--    data) don't have to know about seq_todos.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_todos_biu
BEFORE INSERT OR UPDATE ON todos
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    IF :NEW.id IS NULL THEN
      :NEW.id := seq_todos.NEXTVAL;
    END IF;
    IF :NEW.created_at IS NULL THEN
      :NEW.created_at := SYSTIMESTAMP;
    END IF;
    :NEW.updated_at := SYSTIMESTAMP;
  ELSIF UPDATING THEN
    :NEW.updated_at := SYSTIMESTAMP;
    :NEW.created_at := :OLD.created_at;   -- created_at is immutable
  END IF;
END trg_todos_biu;
/
SHOW ERRORS TRIGGER trg_todos_biu

-- ----------------------------------------------------------------------------
-- 2) Column-level audit trail. Writes one TODO_AUDIT row per changed column
--    (plus a single row for DELETE). Attribution comes from TODO_PKG, so the
--    "who" reflects the business user set via TODO_PKG.set_current_user.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_todos_audit
AFTER INSERT OR UPDATE OR DELETE ON todos
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_user   VARCHAR2(128) := TODO_PKG.current_app_user;

  -- Log only genuine changes (handles NULL transitions correctly).
  PROCEDURE log_change(p_col IN VARCHAR2, p_old IN VARCHAR2, p_new IN VARCHAR2) IS
  BEGIN
    IF p_old IS NULL AND p_new IS NULL THEN
      RETURN;
    END IF;
    IF p_old IS NOT NULL AND p_new IS NOT NULL AND p_old = p_new THEN
      RETURN;
    END IF;

    INSERT INTO todo_audit (id, todo_id, action, column_name,
                            old_value, new_value, changed_by, changed_at)
    VALUES (seq_audit.NEXTVAL, NVL(:NEW.id, :OLD.id), v_action, p_col,
            p_old, p_new, v_user, SYSTIMESTAMP);
  END log_change;
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT';
  ELSIF UPDATING THEN
    v_action := 'UPDATE';
  ELSE
    v_action := 'DELETE';
  END IF;

  IF INSERTING OR UPDATING THEN
    log_change('STATUS',      :OLD.status,                          :NEW.status);
    log_change('TITLE',       :OLD.title,                           :NEW.title);
    log_change('PRIORITY',    TO_CHAR(:OLD.priority),               TO_CHAR(:NEW.priority));
    log_change('CATEGORY_ID', TO_CHAR(:OLD.category_id),            TO_CHAR(:NEW.category_id));
    log_change('USER_ID',     TO_CHAR(:OLD.user_id),                TO_CHAR(:NEW.user_id));
    log_change('PARENT_ID',   TO_CHAR(:OLD.parent_id),              TO_CHAR(:NEW.parent_id));
    log_change('DUE_DATE',    TO_CHAR(:OLD.due_date,'YYYY-MM-DD'),  TO_CHAR(:NEW.due_date,'YYYY-MM-DD'));
    log_change('COMPLETED_AT',TO_CHAR(:OLD.completed_at,'YYYY-MM-DD HH24:MI:SS'),
                              TO_CHAR(:NEW.completed_at,'YYYY-MM-DD HH24:MI:SS'));
  ELSE
    -- DELETE: record the removal and the final status.
    INSERT INTO todo_audit (id, todo_id, action, column_name,
                            old_value, new_value, changed_by, changed_at)
    VALUES (seq_audit.NEXTVAL, :OLD.id, 'DELETE', 'STATUS',
            :OLD.status, NULL, v_user, SYSTIMESTAMP);
  END IF;
END trg_todos_audit;
/
SHOW ERRORS TRIGGER trg_todos_audit

-- ----------------------------------------------------------------------------
-- 3) Enforce the parent/child completion rule at the DATABASE level too, so
--    even a direct UPDATE (bypassing TODO_PKG) cannot mark a parent DONE while
--    it has non-DONE children.
--
--    A compound trigger is used to sidestep the mutating-table restriction:
--    the row section records candidate parents, the after-statement section
--    (which may query TODOS) validates them.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_todos_parent_done
FOR INSERT OR UPDATE ON todos
COMPOUND TRIGGER

  TYPE t_id_tab IS TABLE OF todos.id%TYPE;
  g_done_ids t_id_tab := t_id_tab();

  BEFORE EACH ROW IS
  BEGIN
    -- Only care about rows being (re)set to DONE.
    IF :NEW.status = 'DONE'
       AND (:OLD.status IS NULL OR :OLD.status <> 'DONE') THEN
      g_done_ids.EXTEND;
      g_done_ids(g_done_ids.COUNT) := :NEW.id;
    END IF;
  END BEFORE EACH ROW;

  AFTER STATEMENT IS
    v_open_kids NUMBER;
  BEGIN
    FOR i IN 1 .. g_done_ids.COUNT LOOP
      SELECT COUNT(*)
        INTO v_open_kids
        FROM todos
       WHERE parent_id = g_done_ids(i)
         AND status <> 'DONE';

      IF v_open_kids > 0 THEN
        RAISE_APPLICATION_ERROR(-20010,
          'Todo ' || g_done_ids(i) || ' cannot be DONE: it has ' ||
          v_open_kids || ' unfinished subtask(s)');
      END IF;
    END LOOP;
  END AFTER STATEMENT;

END trg_todos_parent_done;
/
SHOW ERRORS TRIGGER trg_todos_parent_done

PROMPT Triggers created.
