SET DEFINE OFF
SET SERVEROUTPUT ON

INSERT INTO todo_settings (setting_key, setting_value, description)
VALUES ('MAX_ACTIVE_TODOS',    '6',  'Max OPEN/IN_PROGRESS todos per user');
INSERT INTO todo_settings (setting_key, setting_value, description)
VALUES ('POINTS_PER_PRIORITY', '10', 'Points awarded per priority point on completion');
INSERT INTO todo_settings (setting_key, setting_value, description)
VALUES ('STREAK_BONUS',        '5',  'Bonus points per consecutive-day streak level');
INSERT INTO todo_settings (setting_key, setting_value, description)
VALUES ('MAX_PRIORITY',        '5',  'Ceiling for overdue priority escalation');

INSERT INTO users (id, username, email, full_name, total_points, current_streak, last_done_date)
VALUES (seq_users.NEXTVAL, 'alice', 'alice@example.com', 'Alice Anders',  120, 3, TRUNC(SYSDATE)-1);
INSERT INTO users (id, username, email, full_name, total_points, current_streak, last_done_date)
VALUES (seq_users.NEXTVAL, 'bob',   'bob@example.com',   'Bob Brown',      80, 1, TRUNC(SYSDATE)-4);
INSERT INTO users (id, username, email, full_name, total_points, current_streak, last_done_date)
VALUES (seq_users.NEXTVAL, 'carol', 'carol@example.com', 'Carol Clarke',  200, 5, TRUNC(SYSDATE)-1);
INSERT INTO users (id, username, email, full_name, total_points, current_streak, last_done_date)
VALUES (seq_users.NEXTVAL, 'dave',  'dave@example.com',  'Dave Davies',     0, 0, NULL);
INSERT INTO users (id, username, email, full_name, total_points, current_streak, last_done_date)
VALUES (seq_users.NEXTVAL, 'erin',  'erin@example.com',  'Erin Evans',     45, 2, TRUNC(SYSDATE)-3);

INSERT INTO categories (id, name, description)
VALUES (seq_categories.NEXTVAL, 'Work',     'Job and project tasks');
INSERT INTO categories (id, name, description)
VALUES (seq_categories.NEXTVAL, 'Personal', 'Personal errands');
INSERT INTO categories (id, name, description)
VALUES (seq_categories.NEXTVAL, 'Health',   'Health and fitness');
INSERT INTO categories (id, name, description)
VALUES (seq_categories.NEXTVAL, 'Home',     'Household and chores');
INSERT INTO categories (id, name, description)
VALUES (seq_categories.NEXTVAL, 'Learning', 'Study and self-improvement');

DECLARE
  FUNCTION mk(
    p_user      IN NUMBER,
    p_title     IN VARCHAR2,
    p_cat       IN NUMBER,
    p_parent    IN NUMBER,
    p_prio      IN NUMBER,
    p_status    IN VARCHAR2,
    p_due       IN DATE      DEFAULT NULL,
    p_completed IN TIMESTAMP DEFAULT NULL
  ) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    v_id := seq_todos.NEXTVAL;
    INSERT INTO todos (id, user_id, category_id, parent_id, title, description,
                       priority, status, due_date, completed_at)
    VALUES (v_id, p_user, p_cat, p_parent, p_title, NULL,
            p_prio, p_status, p_due, p_completed);
    RETURN v_id;
  END mk;

  v_parent NUMBER;
  v_ignore NUMBER;
BEGIN

  v_ignore := mk(1, 'Prepare Q3 report',    1, NULL, 4, 'IN_PROGRESS', TRUNC(SYSDATE)-2);
  v_ignore := mk(1, 'Email team update',    1, NULL, 2, 'OPEN',        TRUNC(SYSDATE)+2);
  v_ignore := mk(1, 'Book flights',         2, NULL, 3, 'OPEN',        TRUNC(SYSDATE)-5);
  v_ignore := mk(1, 'Renew gym membership', 3, NULL, 2, 'OPEN',        TRUNC(SYSDATE)+10);
  v_ignore := mk(1, 'Fix leaking tap',      4, NULL, 3, 'OPEN',        TRUNC(SYSDATE)-1);
  v_ignore := mk(1, 'Read Oracle docs',     5, NULL, 1, 'OPEN',        TRUNC(SYSDATE)+14);
  v_ignore := mk(1, 'Submit taxes',         1, NULL, 5, 'DONE',        TRUNC(SYSDATE)-20,
                 SYSTIMESTAMP - INTERVAL '18' DAY);

  v_parent := mk(2, 'Move apartment', 2, NULL, 4, 'OPEN', TRUNC(SYSDATE)+7);
  v_ignore := mk(2, 'Pack boxes',       2, v_parent, 3, 'OPEN',  TRUNC(SYSDATE)+3);
  v_ignore := mk(2, 'Hire movers',      2, v_parent, 3, 'DONE',  TRUNC(SYSDATE)-1,
                 SYSTIMESTAMP - INTERVAL '1' DAY);
  v_ignore := mk(2, 'Change address',   2, v_parent, 2, 'OPEN',  TRUNC(SYSDATE)+5);
  v_ignore := mk(2, 'Morning gym',      3, NULL,     2, 'DONE',  TRUNC(SYSDATE)-2,
                 SYSTIMESTAMP - INTERVAL '2' DAY);

  v_parent := mk(3, 'Launch website', 1, NULL, 5, 'IN_PROGRESS', TRUNC(SYSDATE)+4);
  v_ignore := mk(3, 'Design mockups',   1, v_parent, 4, 'DONE',        TRUNC(SYSDATE)-3,
                 SYSTIMESTAMP - INTERVAL '3' DAY);
  v_ignore := mk(3, 'Build backend',    1, v_parent, 5, 'IN_PROGRESS', TRUNC(SYSDATE)+1);
  v_ignore := mk(3, 'Deploy to prod',   1, v_parent, 4, 'OPEN',        TRUNC(SYSDATE)+3);
  v_ignore := mk(3, 'Write blog post',  5, NULL,     2, 'DONE',        TRUNC(SYSDATE)-6,
                 SYSTIMESTAMP - INTERVAL '5' DAY);
  v_ignore := mk(3, 'Morning run',      3, NULL,     1, 'DONE',        TRUNC(SYSDATE),
                 SYSTIMESTAMP - INTERVAL '2' HOUR);

  v_ignore := mk(4, 'Learn PL/SQL',      5, NULL, 2, 'OPEN',        TRUNC(SYSDATE)+8);
  v_ignore := mk(4, 'Set up Oracle XE',  5, NULL, 3, 'DONE',        TRUNC(SYSDATE)-7,
                 SYSTIMESTAMP - INTERVAL '7' DAY);
  v_ignore := mk(4, 'Back up database',  1, NULL, 5, 'OPEN',        TRUNC(SYSDATE)-3);
  v_ignore := mk(4, 'Refactor triggers', 1, NULL, 3, 'IN_PROGRESS', TRUNC(SYSDATE)+2);
  v_ignore := mk(4, 'Review PR',         1, NULL, 2, 'OPEN',        TRUNC(SYSDATE)+1);

  v_ignore := mk(5, 'Doctor appointment', 3, NULL, 4, 'OPEN',      TRUNC(SYSDATE)-1);
  v_ignore := mk(5, 'Buy groceries',      2, NULL, 2, 'OPEN',      TRUNC(SYSDATE)+1);
  v_ignore := mk(5, 'Call mom',           2, NULL, 1, 'DONE',      TRUNC(SYSDATE)-1,
                 SYSTIMESTAMP - INTERVAL '1' DAY);
  v_ignore := mk(5, 'Yoga class',         3, NULL, 2, 'CANCELLED', TRUNC(SYSDATE)-2);
  v_parent := mk(5, 'Plan vacation',      2, NULL, 3, 'OPEN',      TRUNC(SYSDATE)+20);
  v_ignore := mk(5, 'Book hotel',         2, v_parent, 3, 'OPEN',  TRUNC(SYSDATE)+15);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Seed data inserted.');
END;
/

PROMPT Seed data loaded.
