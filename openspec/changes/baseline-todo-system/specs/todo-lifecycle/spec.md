## ADDED Requirements

### Requirement: Active-todo cap on creation
`TODO_PKG.add_todo` SHALL reject creating a new todo for a user who already
has `MAX_ACTIVE_TODOS` (from `TODO_SETTINGS`, default 999 if unset, seeded to
6) active todos (`STATUS` in `OPEN`, `IN_PROGRESS`). This rule is owned by the
`TODO_PKG` package and is intentionally duplicated by the UI layer (see
`todo-web-ui` capability, §4.3 of the legacy answer key).

#### Scenario: Add succeeds under the cap
- **WHEN** `add_todo` is called for a user whose active-todo count is below
  `MAX_ACTIVE_TODOS`
- **THEN** a new row is inserted into `TODOS` with `STATUS = 'OPEN'` and the
  new todo's `ID` is returned

#### Scenario: Add fails at the cap
- **WHEN** `add_todo` is called for a user whose active-todo count is already
  `>= MAX_ACTIVE_TODOS`
- **THEN** the call SHALL raise `ORA-20002` and no row SHALL be inserted

#### Scenario: Title is required
- **WHEN** `add_todo` is called with a NULL `p_title`
- **THEN** the call SHALL raise `ORA-20003` and no row SHALL be inserted

### Requirement: Parent-completion gate on completion
`TODO_PKG.complete_todo` SHALL refuse to mark a todo `DONE` while it has any
child todo whose `STATUS` is not `DONE`. This rule is also enforced
independently by the DB-level compound trigger `TRG_TODOS_PARENT_DONE` (see
`todo-audit-and-integrity` capability) and duplicated again by the web UI
(see `todo-web-ui`), so the same rule exists in three layers.

#### Scenario: Complete fails with open children
- **WHEN** `complete_todo` is called for a todo that has at least one child
  whose `STATUS <> 'DONE'`
- **THEN** the call SHALL raise `ORA-20010` and the todo's `STATUS` SHALL
  remain unchanged

#### Scenario: Complete succeeds with no open children
- **WHEN** `complete_todo` is called for a todo with no children, or whose
  children are all `DONE`
- **THEN** the todo's `STATUS` SHALL become `DONE`, `COMPLETED_AT` SHALL be
  set to the current timestamp, and points SHALL be awarded to its owner

#### Scenario: Completing an already-DONE todo is a no-op
- **WHEN** `complete_todo` is called for a todo whose `STATUS` is already
  `DONE`
- **THEN** the procedure SHALL return without error and without re-awarding
  points

#### Scenario: A cancelled todo cannot be completed
- **WHEN** `complete_todo` is called for a todo whose `STATUS` is `CANCELLED`
- **THEN** the call SHALL raise `ORA-20003`

#### Scenario: Completing a non-existent todo
- **WHEN** `complete_todo` is called with an `p_todo_id` that does not exist
  in `TODOS`
- **THEN** the call SHALL raise `ORA-20001`

### Requirement: Points and streak gamification
On each successful completion, `TODO_PKG.award_points` SHALL award the
todo's owner `priority × POINTS_PER_PRIORITY` points (default multiplier 10)
plus a streak bonus of `(new_streak_level − 1) × STREAK_BONUS` (default bonus
5), and SHALL maintain a consecutive-calendar-day completion streak on
`USERS.CURRENT_STREAK` and `USERS.LAST_DONE_DATE`. This logic is implicit —
the `USERS` columns give no hint of the formula; it exists only in
`award_points`.

#### Scenario: First-ever completion starts a streak of 1
- **WHEN** a user with `LAST_DONE_DATE IS NULL` completes a todo
- **THEN** `CURRENT_STREAK` SHALL be set to 1 and no streak bonus SHALL be
  added (bonus = 0 × `STREAK_BONUS`)

#### Scenario: Completing on the next consecutive day increments the streak
- **WHEN** a user's `LAST_DONE_DATE` is exactly one calendar day before today
  and they complete a todo
- **THEN** `CURRENT_STREAK` SHALL increment by 1 and the streak bonus SHALL be
  computed from the incremented streak level

#### Scenario: Skipping a day resets the streak
- **WHEN** a user's `LAST_DONE_DATE` is more than one calendar day before
  today and they complete a todo
- **THEN** `CURRENT_STREAK` SHALL reset to 1

#### Scenario: Multiple completions on the same day do not change the streak
- **WHEN** a user's `LAST_DONE_DATE` is today and they complete another todo
  the same day
- **THEN** `CURRENT_STREAK` SHALL remain unchanged from its current value

### Requirement: Overdue priority escalation
`TODO_PKG.escalate_overdue` SHALL raise the `PRIORITY` of every active todo
(`STATUS` in `OPEN`, `IN_PROGRESS`) whose `DUE_DATE` is in the past by one,
capped at `MAX_PRIORITY` (from `TODO_SETTINGS`, default 5).

#### Scenario: Overdue todo below the cap is escalated
- **WHEN** `escalate_overdue` runs and an active todo has a past `DUE_DATE`
  and `PRIORITY < MAX_PRIORITY`
- **THEN** its `PRIORITY` SHALL be incremented by 1 and it SHALL be counted
  in the returned `p_escalated` count

#### Scenario: Overdue todo already at the cap is not escalated further
- **WHEN** `escalate_overdue` runs and an active todo has a past `DUE_DATE`
  and `PRIORITY = MAX_PRIORITY`
- **THEN** its `PRIORITY` SHALL remain unchanged and it SHALL NOT be counted

#### Scenario: Todos with no due date are never escalated
- **WHEN** `escalate_overdue` runs and a todo has `DUE_DATE IS NULL`
- **THEN** its `PRIORITY` SHALL remain unchanged

### Requirement: Reassignment respects the active-todo cap
`TODO_PKG.reassign_todo` SHALL move a todo to a different user, but SHALL
reject the reassignment if the todo is currently active and the target user
is already at `MAX_ACTIVE_TODOS`.

#### Scenario: Reassign succeeds when target user has room
- **WHEN** `reassign_todo` is called for an active todo and the target
  user's active count is below `MAX_ACTIVE_TODOS`
- **THEN** `TODOS.USER_ID` SHALL be updated to the target user

#### Scenario: Reassign fails when target user is at the cap
- **WHEN** `reassign_todo` is called for an active todo and the target
  user's active count is `>= MAX_ACTIVE_TODOS`
- **THEN** the call SHALL raise `ORA-20002` and `USER_ID` SHALL remain
  unchanged

#### Scenario: Reassigning a non-active todo ignores the cap
- **WHEN** `reassign_todo` is called for a todo whose `STATUS` is `DONE` or
  `CANCELLED`
- **THEN** the reassignment SHALL proceed regardless of the target user's
  active-todo count

#### Scenario: Reassigning to or from a non-existent todo/user
- **WHEN** `reassign_todo` is called with a `p_todo_id` or `p_new_user_id`
  that does not exist
- **THEN** the call SHALL raise `ORA-20001`

### Requirement: Cancel cascade to the open sub-tree
`TODO_PKG.cancel_todo` SHALL set `STATUS = 'CANCELLED'` on the target todo
and on every descendant reachable via `PARENT_ID` (using `CONNECT BY`) whose
current `STATUS` is not `DONE` or `CANCELLED`, leaving already-`DONE`
descendants untouched.

#### Scenario: Cancel cascades through open descendants
- **WHEN** `cancel_todo` is called for a todo that has open (non-`DONE`,
  non-`CANCELLED`) descendants at any depth
- **THEN** the target todo and all such open descendants SHALL have
  `STATUS` set to `CANCELLED`

#### Scenario: Cancel does not touch DONE descendants
- **WHEN** `cancel_todo` is called for a todo with a descendant whose
  `STATUS` is `DONE`
- **THEN** that descendant's `STATUS` SHALL remain `DONE`

#### Scenario: Cancelling a non-existent todo
- **WHEN** `cancel_todo` is called with a `p_todo_id` that does not exist
- **THEN** the call SHALL raise `ORA-20001`

### Requirement: Hierarchical and ranked reporting
`TODO_PKG.get_descendants` SHALL return the full descendant tree of a todo
(depth, id, parent, title, status, priority) via `CONNECT BY`, and
`TODO_PKG.get_user_stats` SHALL return per-user statistics (done/active/
cancelled counts) ranked by `TOTAL_POINTS` using the `RANK()` analytic
function, optionally filtered to a single user.

#### Scenario: get_descendants orders by hierarchy depth and sibling order
- **WHEN** `get_descendants` is called for a todo with subtasks
- **THEN** the result SHALL include one row per descendant with a `depth`
  column reflecting hierarchy level, ordered by `ORDER SIBLINGS BY id`

#### Scenario: get_user_stats ranks all users when no filter is given
- **WHEN** `get_user_stats` is called with `p_user_id = NULL`
- **THEN** the result SHALL include every user, each annotated with a
  `points_rank` computed via `RANK() OVER (ORDER BY total_points DESC)`
