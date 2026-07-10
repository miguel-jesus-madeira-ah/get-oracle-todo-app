## ADDED Requirements

### Requirement: Automatic key and timestamp maintenance
The row-level trigger `TRG_TODOS_BIU` SHALL populate `TODOS.ID` from
`SEQ_TODOS` on insert when not already supplied, SHALL set `CREATED_AT` on
insert when not already supplied, SHALL always refresh `UPDATED_AT` on every
insert or update, and SHALL make `CREATED_AT` immutable after insert by
re-asserting `:OLD.created_at` on every update.

#### Scenario: ID is auto-populated on insert
- **WHEN** a row is inserted into `TODOS` without an explicit `ID`
- **THEN** `TRG_TODOS_BIU` SHALL assign `ID` from `SEQ_TODOS.NEXTVAL`

#### Scenario: CREATED_AT cannot be changed after insert
- **WHEN** an UPDATE statement attempts to change `CREATED_AT` on an existing
  `TODOS` row
- **THEN** `TRG_TODOS_BIU` SHALL overwrite the new value with the original
  `:OLD.created_at`, so the change has no effect

#### Scenario: UPDATED_AT is refreshed on every write
- **WHEN** any INSERT or UPDATE occurs on `TODOS`
- **THEN** `UPDATED_AT` SHALL be set to the current `SYSTIMESTAMP`

### Requirement: Column-level audit trail
The row-level trigger `TRG_TODOS_AUDIT` SHALL write one `TODO_AUDIT` row per
changed column (`STATUS`, `TITLE`, `PRIORITY`, `CATEGORY_ID`, `USER_ID`,
`PARENT_ID`, `DUE_DATE`, `COMPLETED_AT`) on every insert or update to
`TODOS`, and a single `STATUS`-column row on delete, attributing each change
to `TODO_PKG.current_app_user` (the business user set via
`TODO_PKG.set_current_user`, falling back to the database session user).
This logic exists only in the trigger — it is invisible from the schema.

#### Scenario: Unchanged columns are not logged
- **WHEN** an UPDATE on `TODOS` leaves a given tracked column's value
  unchanged (old equals new, or both NULL)
- **THEN** `TRG_TODOS_AUDIT` SHALL NOT insert an audit row for that column

#### Scenario: Changed columns are logged individually
- **WHEN** an UPDATE changes both `STATUS` and `PRIORITY` in the same
  statement
- **THEN** `TRG_TODOS_AUDIT` SHALL insert two separate `TODO_AUDIT` rows, one
  per changed column, each with its own old/new value pair

#### Scenario: Attribution falls back to the DB session user
- **WHEN** a DML statement on `TODOS` occurs without `TODO_PKG.set_current_
  user` having been called in the session
- **THEN** the audit rows' `CHANGED_BY` SHALL be the database session's
  `USER`

#### Scenario: Attribution uses the business user when set
- **WHEN** `TODO_PKG.set_current_user(p_user)` has been called earlier in the
  session
- **THEN** subsequent audit rows' `CHANGED_BY` SHALL be `p_user`

#### Scenario: Delete logs a single STATUS row
- **WHEN** a row is deleted from `TODOS`
- **THEN** `TRG_TODOS_AUDIT` SHALL insert exactly one `TODO_AUDIT` row with
  `ACTION = 'DELETE'`, `COLUMN_NAME = 'STATUS'`, `OLD_VALUE` = the deleted
  row's status, and `NEW_VALUE` = NULL

### Requirement: DB-level parent-completion gate
The compound trigger `TRG_TODOS_PARENT_DONE` SHALL independently enforce that
a todo cannot become `DONE` while it has open (non-`DONE`) children, at the
statement level, so that the rule holds even for raw DML that bypasses
`TODO_PKG.complete_todo`. This duplicates rule enforcement already present in
`TODO_PKG.complete_todo` (see `todo-lifecycle` capability) — intentionally,
as a second, DB-level line of defense.

#### Scenario: Raw UPDATE to DONE is rejected when children are open
- **WHEN** a raw `UPDATE todos SET status = 'DONE' WHERE id = :id` is
  executed (bypassing `TODO_PKG`) for a todo that has at least one child
  whose `STATUS <> 'DONE'`
- **THEN** the statement SHALL fail with `ORA-20010` and the update SHALL be
  rolled back for the whole statement

#### Scenario: Raw UPDATE to DONE succeeds when no children are open
- **WHEN** a raw `UPDATE todos SET status = 'DONE' WHERE id = :id` is
  executed for a todo with no open children
- **THEN** the statement SHALL succeed

#### Scenario: Bulk updates are checked per row after the statement completes
- **WHEN** a single UPDATE statement sets multiple rows to `DONE` in one call
- **THEN** the trigger SHALL collect all newly-`DONE` ids during the
  row-level phase and validate each one's children during the
  `AFTER STATEMENT` phase, raising `ORA-20010` for the first violation found
