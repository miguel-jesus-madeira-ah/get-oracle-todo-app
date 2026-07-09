-- =============================================================================
-- 04_views.sql
-- Reporting views layered over the tables.
-- =============================================================================

SET DEFINE OFF

-- ----------------------------------------------------------------------------
-- Active todos, with resolved category and owner names, and an overdue flag.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_active_todos AS
SELECT t.id,
       t.title,
       t.priority,
       t.status,
       t.due_date,
       u.username        AS owner,
       u.full_name       AS owner_name,
       c.name            AS category,
       t.parent_id,
       p.title           AS parent_title,
       CASE
         WHEN t.due_date IS NOT NULL AND t.due_date < SYSDATE THEN 'Y'
         ELSE 'N'
       END               AS is_overdue
  FROM todos t
  JOIN users      u ON u.id = t.user_id
  LEFT JOIN categories c ON c.id = t.category_id
  LEFT JOIN todos      p ON p.id = t.parent_id
 WHERE t.status IN ('OPEN','IN_PROGRESS');

-- ----------------------------------------------------------------------------
-- Per-user completion summary (counts + completion percentage + gamification).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_user_completion_stats AS
SELECT u.id                                                          AS user_id,
       u.username,
       u.full_name,
       u.total_points,
       u.current_streak,
       COUNT(t.id)                                                   AS total_todos,
       COUNT(CASE WHEN t.status = 'DONE'      THEN 1 END)            AS done_count,
       COUNT(CASE WHEN t.status = 'CANCELLED' THEN 1 END)           AS cancelled_count,
       COUNT(CASE WHEN t.status IN ('OPEN','IN_PROGRESS') THEN 1 END) AS active_count,
       ROUND(100 * COUNT(CASE WHEN t.status = 'DONE' THEN 1 END)
             / NULLIF(COUNT(t.id), 0), 1)                            AS completion_pct
  FROM users u
  LEFT JOIN todos t ON t.user_id = u.id
 GROUP BY u.id, u.username, u.full_name, u.total_points, u.current_streak;

PROMPT Views created.
