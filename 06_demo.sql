-- =============================================================================
-- 06_demo.sql
-- Driver script that exercises every business rule in TODO_PKG and the
-- triggers, INCLUDING the paths that are supposed to fail. Expected failures
-- are caught and printed as "EXPECTED FAILURE: ..." so the script runs clean
-- end to end.
--
-- Run after 01..05. Uses DBMS_OUTPUT and SQL*Plus REFCURSOR printing.
-- =============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR CONTINUE

PROMPT ============================================================
PROMPT 0) Identify the acting business user (feeds the audit trail)
PROMPT ============================================================
BEGIN
  TODO_PKG.set_current_user('DEMO_RUNNER');
  DBMS_OUTPUT.PUT_LINE('Acting as: ' || TODO_PKG.current_app_user);
END;
/

PROMPT ============================================================
PROMPT 1) add_todo -- happy path (Dave is below the active cap)
PROMPT ============================================================
DECLARE
  v_id NUMBER;
BEGIN
  v_id := TODO_PKG.add_todo(
            p_user_id     => 4,
            p_title       => 'Write migration notes',
            p_category_id => 5,
            p_priority    => 2,
            p_due_date    => SYSDATE + 3);
  DBMS_OUTPUT.PUT_LINE('OK: added todo id=' || v_id || ' for dave');
END;
/

PROMPT ============================================================
PROMPT 2) add_todo -- EXPECTED FAILURE: alice is at MAX_ACTIVE_TODOS (6)
PROMPT    Rule lives in TODO_PKG + TODO_SETTINGS, not in the schema.
PROMPT ============================================================
DECLARE
  v_id NUMBER;
BEGIN
  v_id := TODO_PKG.add_todo(p_user_id => 1, p_title => 'One too many');
  DBMS_OUTPUT.PUT_LINE('UNEXPECTED SUCCESS: id=' || v_id);
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('EXPECTED FAILURE (active cap): ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT 3) complete_todo -- EXPECTED FAILURE: parent "Move apartment"
PROMPT    still has unfinished subtasks.
PROMPT ============================================================
DECLARE
  v_id NUMBER;
BEGIN
  SELECT id INTO v_id FROM todos WHERE title = 'Move apartment';
  TODO_PKG.complete_todo(v_id);
  DBMS_OUTPUT.PUT_LINE('UNEXPECTED SUCCESS: parent completed');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('EXPECTED FAILURE (open children): ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT 4) complete_todo -- happy path: finish the children, then the parent.
PROMPT    Completing feeds the points/streak cascade for bob.
PROMPT ============================================================
DECLARE
  v_parent NUMBER;
BEGIN
  SELECT id INTO v_parent FROM todos WHERE title = 'Move apartment';

  FOR r IN (SELECT id FROM todos
             WHERE parent_id = v_parent AND status <> 'DONE') LOOP
    TODO_PKG.complete_todo(r.id);
    DBMS_OUTPUT.PUT_LINE('  completed subtask id=' || r.id);
  END LOOP;

  TODO_PKG.complete_todo(v_parent);
  DBMS_OUTPUT.PUT_LINE('OK: parent "Move apartment" now DONE');
END;
/

PROMPT ============================================================
PROMPT 5) DB-level enforcement -- EXPECTED FAILURE.
PROMPT    A raw UPDATE that bypasses the package is still blocked by the
PROMPT    compound trigger ("Launch website" has open children).
PROMPT ============================================================
BEGIN
  UPDATE todos SET status = 'DONE' WHERE title = 'Launch website';
  DBMS_OUTPUT.PUT_LINE('UNEXPECTED SUCCESS: direct update allowed');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('EXPECTED FAILURE (trigger): ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT 6) reassign_todo -- move "Review PR" from dave to erin.
PROMPT ============================================================
DECLARE
  v_id NUMBER;
BEGIN
  SELECT id INTO v_id FROM todos WHERE title = 'Review PR';
  TODO_PKG.reassign_todo(v_id, 5);   -- 5 = erin
  DBMS_OUTPUT.PUT_LINE('OK: "Review PR" reassigned to erin');
END;
/

PROMPT ============================================================
PROMPT 7) escalate_overdue -- bump priority of overdue active todos.
PROMPT ============================================================
DECLARE
  n NUMBER;
BEGIN
  TODO_PKG.escalate_overdue(n);
  DBMS_OUTPUT.PUT_LINE('OK: escalated ' || n || ' overdue todo(s)');
END;
/

PROMPT ============================================================
PROMPT 8) cancel_todo -- cancels "Plan vacation" AND its open sub-tree.
PROMPT ============================================================
DECLARE
  v_id NUMBER;
BEGIN
  SELECT id INTO v_id FROM todos WHERE title = 'Plan vacation';
  TODO_PKG.cancel_todo(v_id);
  DBMS_OUTPUT.PUT_LINE('OK: cancelled "Plan vacation" and its subtasks');
END;
/

PROMPT ============================================================
PROMPT 9) get_descendants -- hierarchical (CONNECT BY) view of a todo tree.
PROMPT ============================================================
COLUMN depth     FORMAT 99
COLUMN title     FORMAT A28
COLUMN status    FORMAT A12
COLUMN priority  FORMAT 99
VARIABLE rc_tree REFCURSOR
DECLARE
  v_id NUMBER;
BEGIN
  SELECT id INTO v_id FROM todos WHERE title = 'Launch website';
  :rc_tree := TODO_PKG.get_descendants(v_id);
END;
/
PRINT rc_tree

PROMPT ============================================================
PROMPT 10) get_user_stats -- per-user counts + points RANK (analytic).
PROMPT ============================================================
COLUMN username FORMAT A12
VARIABLE rc_stats REFCURSOR
BEGIN
  :rc_stats := TODO_PKG.get_user_stats();
END;
/
PRINT rc_stats

PROMPT ============================================================
PROMPT 11) Views
PROMPT ============================================================
PROMPT -- Active todos (with overdue flag):
COLUMN title    FORMAT A26
COLUMN owner    FORMAT A8
COLUMN category FORMAT A10
SELECT id, title, owner, category, priority, is_overdue
  FROM vw_active_todos
 ORDER BY owner, priority DESC, id;

PROMPT -- Per-user completion stats:
SELECT username, total_todos, done_count, active_count, cancelled_count,
       completion_pct, total_points, current_streak
  FROM vw_user_completion_stats
 ORDER BY total_points DESC;

PROMPT ============================================================
PROMPT 12) Audit trail -- most recent changes recorded by the trigger.
PROMPT ============================================================
COLUMN action      FORMAT A7
COLUMN column_name FORMAT A12
COLUMN old_value   FORMAT A12
COLUMN new_value   FORMAT A12
COLUMN changed_by  FORMAT A12
SELECT todo_id, action, column_name, old_value, new_value, changed_by
  FROM (SELECT * FROM todo_audit ORDER BY id DESC)
 WHERE ROWNUM <= 20
 ORDER BY todo_id, column_name;

COMMIT;

PROMPT ============================================================
PROMPT Demo complete. "EXPECTED FAILURE" lines above are intentional.
PROMPT ============================================================
