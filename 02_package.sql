-- =============================================================================
-- 02_package.sql
-- TODO_PKG: the core business logic. In this legacy design the "application"
-- is essentially this package -- callers only invoke procedures/functions here.
--
-- Oracle-specific features used deliberately:
--   * CONNECT BY hierarchical query in get_descendants().
--   * RANK() analytic function in get_user_stats().
--
-- Several rules are only expressed in the code (not the schema), e.g. the
-- points/streak math and the active-todo cap.
-- =============================================================================

SET DEFINE OFF

CREATE OR REPLACE PACKAGE TODO_PKG AS

  -- Custom application errors (also raised from triggers where relevant).
  e_not_found     EXCEPTION;   -- -20001  todo/user does not exist
  e_max_active    EXCEPTION;   -- -20002  active-todo cap exceeded
  e_invalid_arg   EXCEPTION;   -- -20003  bad argument / illegal transition
  e_open_children EXCEPTION;   -- -20010  parent still has unfinished subtasks
  PRAGMA EXCEPTION_INIT(e_not_found,     -20001);
  PRAGMA EXCEPTION_INIT(e_max_active,    -20002);
  PRAGMA EXCEPTION_INIT(e_invalid_arg,   -20003);
  PRAGMA EXCEPTION_INIT(e_open_children, -20010);

  -- "Business user" attribution used by the audit trigger. Set it once per
  -- session; it defaults to the DB session user if never set.
  PROCEDURE set_current_user(p_user IN VARCHAR2);
  FUNCTION  current_app_user RETURN VARCHAR2;

  -- Core operations ----------------------------------------------------------
  FUNCTION add_todo(
    p_user_id     IN NUMBER,
    p_title       IN VARCHAR2,
    p_category_id IN NUMBER   DEFAULT NULL,
    p_parent_id   IN NUMBER   DEFAULT NULL,
    p_priority    IN NUMBER   DEFAULT 3,
    p_due_date    IN DATE     DEFAULT NULL,
    p_description IN VARCHAR2  DEFAULT NULL
  ) RETURN NUMBER;

  PROCEDURE complete_todo (p_todo_id IN NUMBER);
  PROCEDURE reassign_todo (p_todo_id IN NUMBER, p_new_user_id IN NUMBER);
  PROCEDURE cancel_todo   (p_todo_id IN NUMBER);
  PROCEDURE escalate_overdue (p_escalated OUT NUMBER);

  -- Reporting ----------------------------------------------------------------
  FUNCTION get_user_stats  (p_user_id  IN NUMBER DEFAULT NULL) RETURN SYS_REFCURSOR;
  FUNCTION get_descendants (p_todo_id  IN NUMBER)              RETURN SYS_REFCURSOR;

END TODO_PKG;
/

CREATE OR REPLACE PACKAGE BODY TODO_PKG AS

  -- Session-scoped "who is acting" attribution.
  g_app_user VARCHAR2(128);

  -- --------------------------------------------------------------------------
  -- Private helpers
  -- --------------------------------------------------------------------------

  -- Read a numeric threshold from TODO_SETTINGS. Returns NULL if absent so
  -- callers can supply their own fallback.
  FUNCTION get_setting_num(p_key IN VARCHAR2) RETURN NUMBER IS
    v_val NUMBER;
  BEGIN
    SELECT TO_NUMBER(setting_value) INTO v_val
      FROM todo_settings
     WHERE setting_key = p_key;
    RETURN v_val;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END get_setting_num;

  -- Count a user's "active" work. Note the definition of active
  -- (OPEN + IN_PROGRESS) lives here, not in the schema.
  FUNCTION count_active(p_user_id IN NUMBER) RETURN NUMBER IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM todos
     WHERE user_id = p_user_id
       AND status IN ('OPEN','IN_PROGRESS');
    RETURN v_cnt;
  END count_active;

  -- Gamification: award points and maintain a consecutive-day streak.
  -- This is the "cascade" that complete_todo triggers. The exact formula
  -- (priority * points + streak bonus) is intentionally implicit.
  PROCEDURE award_points(p_user_id IN NUMBER, p_priority IN NUMBER) IS
    v_last       DATE;
    v_streak     NUMBER;
    v_today      DATE := TRUNC(SYSDATE);
    v_new_streak NUMBER;
    v_points     NUMBER;
    v_bonus      NUMBER;
  BEGIN
    SELECT last_done_date, current_streak
      INTO v_last, v_streak
      FROM users
     WHERE id = p_user_id
       FOR UPDATE;

    IF v_last IS NULL OR v_last < v_today - 1 THEN
      v_new_streak := 1;                       -- streak broken / first ever
    ELSIF v_last = v_today - 1 THEN
      v_new_streak := NVL(v_streak, 0) + 1;    -- consecutive day
    ELSE
      v_new_streak := NVL(v_streak, 1);        -- another completion same day
    END IF;

    v_points := p_priority * NVL(get_setting_num('POINTS_PER_PRIORITY'), 10);
    v_bonus  := (v_new_streak - 1) * NVL(get_setting_num('STREAK_BONUS'), 5);

    UPDATE users
       SET total_points   = NVL(total_points, 0) + v_points + v_bonus,
           current_streak = v_new_streak,
           last_done_date = v_today
     WHERE id = p_user_id;
  END award_points;

  -- --------------------------------------------------------------------------
  -- Public: attribution
  -- --------------------------------------------------------------------------
  PROCEDURE set_current_user(p_user IN VARCHAR2) IS
  BEGIN
    g_app_user := p_user;
  END set_current_user;

  FUNCTION current_app_user RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(g_app_user, USER);
  END current_app_user;

  -- --------------------------------------------------------------------------
  -- Public: add_todo
  --   Enforces the per-user active-todo cap (MAX_ACTIVE_TODOS) before insert.
  -- --------------------------------------------------------------------------
  FUNCTION add_todo(
    p_user_id     IN NUMBER,
    p_title       IN VARCHAR2,
    p_category_id IN NUMBER   DEFAULT NULL,
    p_parent_id   IN NUMBER   DEFAULT NULL,
    p_priority    IN NUMBER   DEFAULT 3,
    p_due_date    IN DATE     DEFAULT NULL,
    p_description IN VARCHAR2  DEFAULT NULL
  ) RETURN NUMBER IS
    v_id  NUMBER;
    v_max NUMBER := NVL(get_setting_num('MAX_ACTIVE_TODOS'), 999);
  BEGIN
    IF p_title IS NULL THEN
      RAISE_APPLICATION_ERROR(-20003, 'Title is required');
    END IF;

    -- New todos start OPEN, i.e. they count as active, so the cap applies.
    IF count_active(p_user_id) >= v_max THEN
      RAISE_APPLICATION_ERROR(-20002,
        'User ' || p_user_id || ' already has the maximum of ' || v_max ||
        ' active todos');
    END IF;

    v_id := seq_todos.NEXTVAL;
    INSERT INTO todos (id, user_id, category_id, parent_id,
                       title, description, priority, status, due_date)
    VALUES (v_id, p_user_id, p_category_id, p_parent_id,
            p_title, p_description, p_priority, 'OPEN', p_due_date);

    RETURN v_id;
  END add_todo;

  -- --------------------------------------------------------------------------
  -- Public: complete_todo
  --   Rule: a parent cannot be completed while it has non-DONE children.
  --   Side effect: sets completed_at and cascades into the points/streak calc.
  --   Idempotent for an already-DONE todo.
  -- --------------------------------------------------------------------------
  PROCEDURE complete_todo(p_todo_id IN NUMBER) IS
    v_status    todos.status%TYPE;
    v_priority  todos.priority%TYPE;
    v_user_id   todos.user_id%TYPE;
    v_open_kids NUMBER;
  BEGIN
    SELECT status, priority, user_id
      INTO v_status, v_priority, v_user_id
      FROM todos
     WHERE id = p_todo_id
       FOR UPDATE;

    IF v_status = 'DONE' THEN
      RETURN;                                   -- nothing to do
    ELSIF v_status = 'CANCELLED' THEN
      RAISE_APPLICATION_ERROR(-20003, 'Cannot complete a cancelled todo');
    END IF;

    SELECT COUNT(*)
      INTO v_open_kids
      FROM todos
     WHERE parent_id = p_todo_id
       AND status <> 'DONE';

    IF v_open_kids > 0 THEN
      RAISE_APPLICATION_ERROR(-20010,
        'Todo ' || p_todo_id || ' has ' || v_open_kids ||
        ' unfinished subtask(s); complete them first');
    END IF;

    UPDATE todos
       SET status       = 'DONE',
           completed_at = SYSTIMESTAMP
     WHERE id = p_todo_id;

    -- Cascade: completing a todo feeds the user's points/streak.
    award_points(v_user_id, v_priority);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Todo ' || p_todo_id || ' not found');
  END complete_todo;

  -- --------------------------------------------------------------------------
  -- Public: reassign_todo
  --   Moving an active todo to another user is blocked if that user is
  --   already at the active-todo cap.
  -- --------------------------------------------------------------------------
  PROCEDURE reassign_todo(p_todo_id IN NUMBER, p_new_user_id IN NUMBER) IS
    v_status todos.status%TYPE;
    v_max    NUMBER := NVL(get_setting_num('MAX_ACTIVE_TODOS'), 999);
    v_dummy  NUMBER;
  BEGIN
    -- Validate target user exists.
    SELECT 1 INTO v_dummy FROM users WHERE id = p_new_user_id;

    SELECT status INTO v_status
      FROM todos
     WHERE id = p_todo_id
       FOR UPDATE;

    IF v_status IN ('OPEN','IN_PROGRESS')
       AND count_active(p_new_user_id) >= v_max THEN
      RAISE_APPLICATION_ERROR(-20002,
        'Target user ' || p_new_user_id || ' is at the active-todo limit');
    END IF;

    UPDATE todos SET user_id = p_new_user_id WHERE id = p_todo_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Todo or target user not found (todo=' || p_todo_id ||
        ', user=' || p_new_user_id || ')');
  END reassign_todo;

  -- --------------------------------------------------------------------------
  -- Public: cancel_todo
  --   Cancelling a todo also cancels its entire open sub-tree (CONNECT BY),
  --   but leaves already-DONE descendants untouched.
  -- --------------------------------------------------------------------------
  PROCEDURE cancel_todo(p_todo_id IN NUMBER) IS
    v_dummy NUMBER;
  BEGIN
    UPDATE todos
       SET status = 'CANCELLED'
     WHERE status NOT IN ('DONE','CANCELLED')
       AND id IN (
             SELECT id
               FROM todos
              START WITH id = p_todo_id
              CONNECT BY PRIOR id = parent_id
           );

    IF SQL%ROWCOUNT = 0 THEN
      -- Distinguish "not found" from "already terminal".
      SELECT 1 INTO v_dummy FROM todos WHERE id = p_todo_id;
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Todo ' || p_todo_id || ' not found');
  END cancel_todo;

  -- --------------------------------------------------------------------------
  -- Public: escalate_overdue
  --   Bumps the priority of overdue active todos by one, capped at MAX_PRIORITY.
  --   Returns the number of rows escalated.
  -- --------------------------------------------------------------------------
  PROCEDURE escalate_overdue(p_escalated OUT NUMBER) IS
    v_max_prio NUMBER := NVL(get_setting_num('MAX_PRIORITY'), 5);
  BEGIN
    UPDATE todos
       SET priority = LEAST(priority + 1, v_max_prio)
     WHERE status IN ('OPEN','IN_PROGRESS')
       AND due_date IS NOT NULL
       AND due_date < SYSDATE
       AND priority < v_max_prio;

    p_escalated := SQL%ROWCOUNT;
  END escalate_overdue;

  -- --------------------------------------------------------------------------
  -- Public: get_descendants
  --   Hierarchical fetch of a todo and all of its descendants.
  -- --------------------------------------------------------------------------
  FUNCTION get_descendants(p_todo_id IN NUMBER) RETURN SYS_REFCURSOR IS
    rc SYS_REFCURSOR;
  BEGIN
    OPEN rc FOR
      SELECT LEVEL      AS depth,
             id,
             parent_id,
             title,
             status,
             priority
        FROM todos
       START WITH id = p_todo_id
     CONNECT BY PRIOR id = parent_id
       ORDER SIBLINGS BY id;
    RETURN rc;
  END get_descendants;

  -- --------------------------------------------------------------------------
  -- Public: get_user_stats
  --   Per-user counts plus a global points ranking (RANK analytic). The rank
  --   is computed across ALL users even when a single user is requested.
  -- --------------------------------------------------------------------------
  FUNCTION get_user_stats(p_user_id IN NUMBER DEFAULT NULL) RETURN SYS_REFCURSOR IS
    rc SYS_REFCURSOR;
  BEGIN
    OPEN rc FOR
      SELECT *
        FROM (
          SELECT u.id                                                        AS user_id,
                 u.username,
                 u.total_points,
                 u.current_streak,
                 COUNT(CASE WHEN t.status = 'DONE' THEN 1 END)               AS done_count,
                 COUNT(CASE WHEN t.status IN ('OPEN','IN_PROGRESS') THEN 1 END) AS active_count,
                 COUNT(CASE WHEN t.status = 'CANCELLED' THEN 1 END)          AS cancelled_count,
                 RANK() OVER (ORDER BY u.total_points DESC)                  AS points_rank
            FROM users u
            LEFT JOIN todos t ON t.user_id = u.id
           GROUP BY u.id, u.username, u.total_points, u.current_streak
        )
       WHERE p_user_id IS NULL OR user_id = p_user_id
       ORDER BY points_rank, username;
    RETURN rc;
  END get_user_stats;

END TODO_PKG;
/

SHOW ERRORS PACKAGE TODO_PKG
SHOW ERRORS PACKAGE BODY TODO_PKG

PROMPT Package TODO_PKG compiled.
