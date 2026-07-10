## ADDED Requirements

### Requirement: Todo creation with active-limit enforcement
The system SHALL allow creating a todo for a user with a title, optional
category, optional parent (for subtasks), priority (1-5, default 3), optional
due date, and optional description. The system SHALL reject creation if the
title is null, and SHALL reject creation if the target user already has a
number of active todos (status OPEN or IN_PROGRESS) greater than or equal to
the `MAX_ACTIVE_TODOS` setting (default 6).

#### Scenario: Successful todo creation
- **WHEN** a user with fewer than `MAX_ACTIVE_TODOS` active todos creates a
  todo with a non-null title
- **THEN** the system inserts a new todo with status OPEN and returns its
  generated id

#### Scenario: Creation blocked by missing title
- **WHEN** a todo is created with a null title
- **THEN** the system raises error -20003 ("Title is required") and no row
  is inserted

#### Scenario: Creation blocked by active-todo limit
- **WHEN** a user already has `MAX_ACTIVE_TODOS` or more todos in status OPEN
  or IN_PROGRESS
- **THEN** the system raises error -20002 indicating the user is at the
  active-todo limit and no row is inserted

### Requirement: Todo priority, status, and hierarchy constraints
Each todo SHALL have a priority between 1 and 5, a status of one of OPEN,
IN_PROGRESS, DONE, or CANCELLED, and an optional parent todo id that SHALL
NOT reference the todo itself.

#### Scenario: Priority out of range rejected
- **WHEN** a todo is inserted or updated with priority outside 1-5
- **THEN** the database CHECK constraint `ck_todos_priority` rejects the
  operation

#### Scenario: Self-parenting rejected
- **WHEN** a todo's parent_id is set equal to its own id
- **THEN** the database CHECK constraint `ck_todos_no_self` rejects the
  operation

### Requirement: Completion requires all subtasks done
The system SHALL prevent marking a todo as DONE if it has any direct
subtask (child todo) whose status is not DONE. This SHALL be enforced both
by the `TODO_PKG.complete_todo` procedure and by the `trg_todos_parent_done`
compound trigger for any direct update to a todo's status.

#### Scenario: Complete a todo with no open subtasks
- **WHEN** `complete_todo` is called for a todo with status OPEN or
  IN_PROGRESS and no child todo in a non-DONE status
- **THEN** the todo's status becomes DONE, completed_at is set to the
  current timestamp, and points are awarded to the todo's owner

#### Scenario: Complete a todo with open subtasks is blocked
- **WHEN** `complete_todo` is called for a todo that has at least one child
  todo not in status DONE
- **THEN** the system raises error -20010 identifying the number of
  unfinished subtasks and the todo remains unchanged

#### Scenario: Completing an already-DONE todo is a no-op
- **WHEN** `complete_todo` is called for a todo already in status DONE
- **THEN** the procedure returns without error and without re-awarding
  points

#### Scenario: Cancelled todo cannot be completed
- **WHEN** `complete_todo` is called for a todo in status CANCELLED
- **THEN** the system raises error -20003 ("Cannot complete a cancelled
  todo")

#### Scenario: Direct update to DONE bypassing the package is also blocked
- **WHEN** a todo's status is updated directly (not via `complete_todo`) to
  DONE while it has unfinished child todos
- **THEN** the `trg_todos_parent_done` trigger raises error -20010 and the
  transaction's update is rejected

### Requirement: Reassigning a todo respects the target user's active-todo limit
The system SHALL allow reassigning a todo to a different user via
`TODO_PKG.reassign_todo`, but SHALL reject the reassignment if the todo is
currently active (OPEN or IN_PROGRESS) and the target user is already at the
active-todo limit.

#### Scenario: Successful reassignment
- **WHEN** a todo is reassigned to a user who has fewer than
  `MAX_ACTIVE_TODOS` active todos
- **THEN** the todo's user_id is updated to the target user

#### Scenario: Reassignment blocked by target user's limit
- **WHEN** an active todo is reassigned to a user already at the
  active-todo limit
- **THEN** the system raises error -20002 and the todo's user_id is
  unchanged

#### Scenario: Reassignment to a nonexistent user or todo fails
- **WHEN** `reassign_todo` is called with a todo id or target user id that
  does not exist
- **THEN** the system raises error -20001

### Requirement: Cancelling a todo cascades to its subtree
The system SHALL allow cancelling a todo via `TODO_PKG.cancel_todo`, which
SHALL set the status of the todo and all of its descendant todos
(recursively, via parent_id) to CANCELLED, skipping any todo already in
status DONE or CANCELLED.

#### Scenario: Cancel a todo cancels its open descendants
- **WHEN** `cancel_todo` is called for a todo that has child and grandchild
  todos not yet DONE or CANCELLED
- **THEN** the todo and all such descendants are set to status CANCELLED

#### Scenario: Cancel does not affect already-completed descendants
- **WHEN** `cancel_todo` is called for a todo whose descendant is already
  DONE
- **THEN** that descendant's status remains DONE

#### Scenario: Cancelling a nonexistent todo fails
- **WHEN** `cancel_todo` is called with an id that does not exist
- **THEN** the system raises error -20001

### Requirement: Overdue todos are automatically escalated in priority
The system SHALL provide `TODO_PKG.escalate_overdue`, which SHALL increase
the priority of every active todo (status OPEN or IN_PROGRESS) with a
due_date in the past by 1, capped at the `MAX_PRIORITY` setting (default 5),
and SHALL report the count of todos escalated.

#### Scenario: Overdue todo below max priority is escalated
- **WHEN** `escalate_overdue` runs and a todo is OPEN, has a due_date before
  the current date, and priority less than `MAX_PRIORITY`
- **THEN** its priority is increased by 1 and it is counted in the output
  parameter

#### Scenario: Todo already at max priority is not changed
- **WHEN** an overdue active todo's priority already equals `MAX_PRIORITY`
- **THEN** its priority is left unchanged and it is not counted

#### Scenario: Todos without a due date are unaffected
- **WHEN** an active todo has a null due_date
- **THEN** `escalate_overdue` does not modify its priority

### Requirement: Automatic timestamp maintenance
The system SHALL automatically set `created_at` on insert (if not supplied)
and `updated_at` on every insert or update of a todo row, preserving the
original `created_at` on updates.

#### Scenario: Insert sets created_at and updated_at
- **WHEN** a new todo row is inserted without explicit created_at
- **THEN** `trg_todos_biu` sets created_at and updated_at to the current
  timestamp

#### Scenario: Update refreshes updated_at but not created_at
- **WHEN** an existing todo row is updated
- **THEN** `trg_todos_biu` sets updated_at to the current timestamp and
  preserves the original created_at value
