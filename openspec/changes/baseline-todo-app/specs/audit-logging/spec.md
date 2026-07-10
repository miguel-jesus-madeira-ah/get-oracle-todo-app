## ADDED Requirements

### Requirement: Column-Level Change Audit
The system SHALL record an audit trail entry for every meaningful
insert/update/delete on the `todos` table, capturing which column changed,
its old and new values, who made the change, and when.

#### Scenario: Insert audit
- **WHEN** a new todo row is inserted
- **THEN** audit entries are written for tracked columns (STATUS, TITLE,
  PRIORITY, CATEGORY_ID, USER_ID, PARENT_ID, DUE_DATE, COMPLETED_AT) whose
  new value is non-null, with action `INSERT`

#### Scenario: Update audit only for changed columns
- **WHEN** an existing todo row is updated
- **THEN** an audit entry is written only for each tracked column whose
  value actually differs between old and new (unchanged columns produce no
  audit row), with action `UPDATE`

#### Scenario: Delete audit
- **WHEN** a todo row is deleted
- **THEN** a single audit entry is written with action `DELETE`, recording
  the prior status value

#### Scenario: Attribution of changes
- **WHEN** any tracked change occurs
- **THEN** the audit entry's `changed_by` reflects the application user set
  via `TODO_PKG.set_current_user`, falling back to the database session
  user (`USER`) if none was set

### Requirement: Audit Trail Immutability of History
The system SHALL retain historical audit rows independent of subsequent
changes to the `todos` table (audit rows are append-only and are not
updated or deleted as part of normal todo operations).

#### Scenario: Audit rows persist after further changes
- **WHEN** a todo is updated multiple times after an initial audit entry was
  written
- **THEN** all prior audit entries for that todo remain unchanged in
  `todo_audit`
