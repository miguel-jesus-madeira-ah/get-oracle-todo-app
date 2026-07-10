## ADDED Requirements

### Requirement: Column-level change tracking for todos
The system SHALL record an audit entry in `todo_audit` for every insert,
update, or delete on the `todos` table, capturing the todo id, the action
(INSERT/UPDATE/DELETE), the affected column name, old and new values, the
acting user, and the timestamp.

#### Scenario: Insert is audited
- **WHEN** a new todo row is inserted
- **THEN** `trg_todos_audit` records audit rows for the INSERT action

#### Scenario: Update logs only changed columns
- **WHEN** a todo row is updated and only its status and priority columns
  change value
- **THEN** the trigger inserts audit rows for STATUS and PRIORITY only,
  skipping columns whose old and new values are equal or both null

#### Scenario: Delete is audited
- **WHEN** a todo row is deleted
- **THEN** the trigger inserts a single audit row with action DELETE and
  column_name STATUS capturing the prior status

### Requirement: Audit entries record the acting application user
The system SHALL attribute each audit entry to the application-level user
set via `TODO_PKG.set_current_user`, falling back to the database session
user (`USER`) if no application user has been set.

#### Scenario: Audit entry attributed to the web session user
- **WHEN** a web request sets the current app user to a logged-in
  username before modifying a todo
- **THEN** resulting audit rows record that username as changed_by

#### Scenario: Audit entry falls back to database user
- **WHEN** a todo is modified without any prior call to
  `TODO_PKG.set_current_user` in the session
- **THEN** resulting audit rows record the database session's `USER` value
  as changed_by

### Requirement: Admins can view the audit log
The system SHALL allow users with the admin role to view the 100 most
recent audit entries, ordered most-recent first, and SHALL deny this view to
non-admin users.

#### Scenario: Admin views recent audit entries
- **WHEN** an admin requests the audit log page
- **THEN** the system displays up to the 100 most recent `todo_audit` rows
  ordered by id descending

#### Scenario: Non-admin is denied the audit log
- **WHEN** a non-admin user requests the audit log page
- **THEN** the system displays an access-denied message instead of audit
  data
