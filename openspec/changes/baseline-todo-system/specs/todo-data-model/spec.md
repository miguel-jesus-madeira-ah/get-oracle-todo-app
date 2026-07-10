## ADDED Requirements

### Requirement: Users
The system SHALL store application users in the `USERS` table (schema layer,
`01_schema.sql`), keyed by a sequence-generated `ID` (`SEQ_USERS`), with a
unique `USERNAME`, a gamification state (`TOTAL_POINTS`, `CURRENT_STREAK`,
`LAST_DONE_DATE`), and an `IS_ACTIVE` flag constrained to `'Y'`/`'N'`.

#### Scenario: Username uniqueness enforced by schema
- **WHEN** an INSERT attempts to create a user with a `USERNAME` that already
  exists
- **THEN** the unique constraint `UQ_USERS_UNAME` SHALL reject the insert

#### Scenario: Inactive users are excluded from authentication
- **WHEN** `IS_ACTIVE = 'N'` for a user
- **THEN** `TODO_UI_AUTH.authenticate` (see `todo-web-auth` capability) SHALL
  treat that user as not found

### Requirement: Categories
The system SHALL store optional todo categories in the `CATEGORIES` table,
keyed by `SEQ_CATEGORIES`, with a unique `NAME`.

#### Scenario: Category name uniqueness enforced by schema
- **WHEN** an INSERT attempts to create a category with a `NAME` that already
  exists
- **THEN** the unique constraint `UQ_CATEGORIES_NAME` SHALL reject the insert

### Requirement: Todos and hierarchy
The system SHALL store todos in the `TODOS` table, keyed by `SEQ_TODOS`, each
belonging to exactly one user (`USER_ID`, FK to `USERS`) and optionally one
category (`CATEGORY_ID`, FK to `CATEGORIES`). A todo MAY reference a parent
todo via `PARENT_ID` (self-referencing FK to `TODOS`), forming a hierarchy of
subtasks of arbitrary depth.

#### Scenario: A todo cannot be its own parent (schema-level)
- **WHEN** an INSERT or UPDATE sets `PARENT_ID` equal to the todo's own `ID`
- **THEN** the check constraint `CK_TODOS_NO_SELF` SHALL reject the operation

#### Scenario: Status is restricted to four values
- **WHEN** `STATUS` is set to any value other than `OPEN`, `IN_PROGRESS`,
  `DONE`, or `CANCELLED`
- **THEN** the check constraint `CK_TODOS_STATUS` SHALL reject the operation

#### Scenario: Priority is restricted to 1-5
- **WHEN** `PRIORITY` is set outside the range 1 to 5
- **THEN** the check constraint `CK_TODOS_PRIORITY` SHALL reject the operation

#### Scenario: "Active" is a code-level concept, not a column
- **WHEN** any part of the system needs to know whether a todo is "active"
- **THEN** it SHALL treat a todo as active if and only if `STATUS` is `OPEN`
  or `IN_PROGRESS`; there is no `IS_ACTIVE` column on `TODOS` — this
  definition lives only in `TODO_PKG`, `TODO_UI_PKG`, and the reporting views

### Requirement: Business settings table
The system SHALL store tunable business-rule thresholds as key/value rows in
`TODO_SETTINGS` (`SETTING_KEY` primary key, `SETTING_VALUE` as text), rather
than as hard-coded constants or schema columns, so that changing a threshold
does not require a code deployment.

#### Scenario: Missing setting falls back to a hard-coded default
- **WHEN** a lookup of a setting key (e.g. `MAX_ACTIVE_TODOS`,
  `POINTS_PER_PRIORITY`, `STREAK_BONUS`, `MAX_PRIORITY`) finds no row
- **THEN** the calling PL/SQL code SHALL fall back to an in-code default
  (`MAX_ACTIVE_TODOS`→999, `POINTS_PER_PRIORITY`→10, `STREAK_BONUS`→5,
  `MAX_PRIORITY`→5) rather than raising an error

### Requirement: Audit table structure
The system SHALL store column-level change history in `TODO_AUDIT`, keyed by
`SEQ_AUDIT`, recording `TODO_ID`, `ACTION` (`INSERT`/`UPDATE`/`DELETE`),
`COLUMN_NAME`, `OLD_VALUE`, `NEW_VALUE`, `CHANGED_BY`, and `CHANGED_AT`.

#### Scenario: Action is restricted to three values
- **WHEN** `ACTION` is set to any value other than `INSERT`, `UPDATE`, or
  `DELETE`
- **THEN** the check constraint `CK_AUDIT_ACTION` SHALL reject the operation

### Requirement: Supporting indexes
The system SHALL maintain indexes on `TODOS.USER_ID`, `TODOS.CATEGORY_ID`,
`TODOS.PARENT_ID`, `TODOS.STATUS`, `TODOS.DUE_DATE`, and
`TODO_AUDIT.TODO_ID` to support the lookup patterns used by `TODO_PKG`, the
reporting views, and the web UI's filtered listings.

#### Scenario: Status filter uses an index
- **WHEN** the active-todo count or the overdue-escalation sweep filters by
  `STATUS`
- **THEN** the query SHALL be able to use `IX_TODOS_STATUS` to avoid a full
  table scan
