## ADDED Requirements

### Requirement: Todo Creation
The system SHALL allow creating a todo for a user with a required title and
optional category, parent todo, priority (1-5, default 3), due date, and
description, and SHALL reject creation when the user is already at the
active-todo limit.

#### Scenario: Successful creation
- **WHEN** a title is supplied and the user's active-todo count is below the
  `MAX_ACTIVE_TODOS` setting (default 999 if unset)
- **THEN** a new todo row is inserted with status `OPEN` and a generated id

#### Scenario: Missing title
- **WHEN** the title is NULL
- **THEN** the system raises error -20003 ("Title is required") and no row
  is inserted

#### Scenario: Active-todo limit reached
- **WHEN** the user's count of todos in status `OPEN` or `IN_PROGRESS` is
  already at or above `MAX_ACTIVE_TODOS`
- **THEN** the system raises error -20002 and no row is inserted

### Requirement: Todo Status Lifecycle
A todo SHALL have exactly one status of `OPEN`, `IN_PROGRESS`, `DONE`, or
`CANCELLED`, and status transitions SHALL be constrained: a todo cannot
become `DONE` while it has unfinished (non-`DONE`) child todos, and a
`CANCELLED` todo cannot be completed.

#### Scenario: Completing a todo with no open children
- **WHEN** `complete_todo` is called on a todo whose status is `OPEN` or
  `IN_PROGRESS` and all direct children (if any) are `DONE`
- **THEN** the todo's status becomes `DONE`, `completed_at` is set, and
  points are awarded to its owner

#### Scenario: Completing an already-done todo
- **WHEN** `complete_todo` is called on a todo already in status `DONE`
- **THEN** the call is a no-op (no error, no re-award of points)

#### Scenario: Completing a cancelled todo
- **WHEN** `complete_todo` is called on a todo in status `CANCELLED`
- **THEN** the system raises error -20003

#### Scenario: Completing a todo with unfinished children
- **WHEN** `complete_todo` is called on a todo that has one or more direct
  children not in status `DONE`
- **THEN** the system raises error -20010 and the todo's status is unchanged

#### Scenario: Direct update to DONE via UPDATE statement
- **WHEN** a todo's `status` column is set to `DONE` via any UPDATE
  (not only through `complete_todo`) while it has unfinished children
- **THEN** the `trg_todos_parent_done` trigger raises error -20010 and the
  statement fails

#### Scenario: Todo not found
- **WHEN** `complete_todo` is called with an id that does not exist
- **THEN** the system raises error -20001

### Requirement: Hierarchical Subtasks
Todos SHALL support a self-referencing parent/child hierarchy via
`parent_id`, and a todo SHALL NOT be its own parent.

#### Scenario: Creating a subtask
- **WHEN** a todo is created or updated with `parent_id` referencing another
  existing todo
- **THEN** the todo is linked as a child of that parent

#### Scenario: Self-parenting rejected
- **WHEN** a todo's `parent_id` is set equal to its own `id`
- **THEN** the database CHECK constraint `ck_todos_no_self` rejects the
  operation (schema level) and/or `TODO_UI_PKG.update_todo` raises error
  -20003 when detected before the update

#### Scenario: Listing descendants
- **WHEN** `get_descendants` (or `fn_todo_descendants`) is called for a todo
  id
- **THEN** the system returns all descendant todos (recursive, via
  `CONNECT BY PRIOR`) with their depth level, ordered by sibling order

### Requirement: Todo Reassignment
The system SHALL allow reassigning an active todo to a different user,
subject to that user's active-todo limit.

#### Scenario: Successful reassignment
- **WHEN** `reassign_todo` is called with a valid todo id and a valid target
  user id whose active-todo count is below the limit
- **THEN** the todo's `user_id` is updated to the target user

#### Scenario: Target user at limit
- **WHEN** the todo's status is `OPEN` or `IN_PROGRESS` and the target
  user's active-todo count is already at or above `MAX_ACTIVE_TODOS`
- **THEN** the system raises error -20002 and the todo is not reassigned

#### Scenario: Todo or user not found
- **WHEN** the todo id or target user id does not exist
- **THEN** the system raises error -20001

### Requirement: Todo Cancellation Cascades
Cancelling a todo SHALL cancel that todo and all of its descendants that are
not already `DONE` or `CANCELLED`.

#### Scenario: Cancel a todo with active descendants
- **WHEN** `cancel_todo` is called on a todo id
- **THEN** that todo and all descendants (recursively) whose status is not
  `DONE` or `CANCELLED` are set to `CANCELLED`

#### Scenario: Cancel a nonexistent todo
- **WHEN** `cancel_todo` is called with an id that does not exist
- **THEN** the system raises error -20001

### Requirement: Overdue Escalation
The system SHALL provide a batch operation that increases the priority of
overdue, still-active todos by one level, capped at the configured maximum
priority.

#### Scenario: Escalating overdue todos
- **WHEN** `escalate_overdue` is run
- **THEN** every todo with status `OPEN` or `IN_PROGRESS`, a non-null
  `due_date` in the past, and priority below `MAX_PRIORITY` (default 5) has
  its priority incremented by one (not exceeding `MAX_PRIORITY`), and the
  count of escalated rows is returned

### Requirement: Active Todos View
The system SHALL expose a view of all non-terminal (`OPEN`/`IN_PROGRESS`)
todos enriched with owner, category, parent title, and an overdue flag.

#### Scenario: Overdue flag computation
- **WHEN** a todo's `due_date` is non-null and earlier than the current date
- **THEN** `vw_active_todos.is_overdue` returns `Y`, otherwise `N`

### Requirement: Row Timestamps
The system SHALL automatically maintain `created_at` and `updated_at`
timestamps on the `todos` table.

#### Scenario: Insert sets timestamps
- **WHEN** a todo row is inserted without explicit `id`, `created_at`
- **THEN** `id` is populated from `seq_todos`, and `created_at`/`updated_at`
  are set to the current timestamp

#### Scenario: Update preserves created_at
- **WHEN** an existing todo row is updated
- **THEN** `updated_at` is refreshed to the current timestamp and
  `created_at` remains unchanged
