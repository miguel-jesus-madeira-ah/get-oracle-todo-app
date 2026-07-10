## ADDED Requirements

### Requirement: Active todos view
`VW_ACTIVE_TODOS` SHALL expose every todo whose `STATUS` is `OPEN` or
`IN_PROGRESS`, joined to its owning user, optional category, and optional
parent todo, with a computed `IS_OVERDUE` flag (`'Y'` when `DUE_DATE` is set
and in the past, else `'N'`).

#### Scenario: Only active todos appear
- **WHEN** a todo's `STATUS` is `DONE` or `CANCELLED`
- **THEN** it SHALL NOT appear in `VW_ACTIVE_TODOS`

#### Scenario: Overdue flag reflects due date vs. current time
- **WHEN** an active todo has a `DUE_DATE` earlier than `SYSDATE`
- **THEN** `IS_OVERDUE` SHALL be `'Y'` for that row; otherwise `'N'`

#### Scenario: Category and parent are optional
- **WHEN** a todo has no `CATEGORY_ID` or no `PARENT_ID`
- **THEN** the corresponding `CATEGORY`/`PARENT_TITLE` columns SHALL be NULL
  rather than excluding the row (LEFT JOIN semantics)

### Requirement: User completion stats view
`VW_USER_COMPLETION_STATS` SHALL expose, per user, total todos, done count,
cancelled count, active count, and a completion percentage
(`100 × done_count / total_todos`, rounded to 1 decimal, NULL-safe when a
user has zero todos).

#### Scenario: User with no todos has a NULL-safe completion percentage
- **WHEN** a user has zero rows in `TODOS`
- **THEN** `completion_pct` SHALL be NULL (via `NULLIF`), not a
  divide-by-zero error

#### Scenario: Every user appears even with no todos
- **WHEN** a user has never created a todo
- **THEN** the user SHALL still appear in `VW_USER_COMPLETION_STATS` (via
  LEFT JOIN) with all todo-derived counts equal to 0

### Requirement: Per-user dashboard view
`VW_TODO_DASHBOARD` SHALL expose, per user, an `open_count` (active todos),
an `overdue_count` (active todos with a past due date), and a `done_count`,
for use by the web UI's home page.

#### Scenario: Overdue count is a subset of open count
- **WHEN** computing `VW_TODO_DASHBOARD` for a user
- **THEN** `overdue_count` SHALL only include todos that are also counted in
  `open_count` (i.e. `STATUS` in `OPEN`/`IN_PROGRESS` AND a past due date)

### Requirement: Pipelined descendant function
`FN_TODO_DESCENDANTS` SHALL return a pipelined table (`TODO_TREE_TAB` of
`TODO_TREE_ROW`) of a todo's full descendant hierarchy via `CONNECT BY`,
including each descendant's owner username, for use in the web UI's
subtasks page and as a queryable table-function alternative to
`TODO_PKG.get_descendants`'s `SYS_REFCURSOR`.

#### Scenario: Descendants are ordered by hierarchy depth and siblings
- **WHEN** `FN_TODO_DESCENDANTS` is queried for a todo with nested subtasks
- **THEN** rows SHALL be returned with `START WITH`/`CONNECT BY PRIOR` order
  (`ORDER SIBLINGS BY id`), each annotated with its `depth` (`LEVEL`)
