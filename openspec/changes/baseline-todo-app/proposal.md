## Why

The Oracle Todo application is a legacy system with all business logic embedded in
PL/SQL packages, triggers, and views. There is no OpenSpec baseline describing its
current behavior, so future modernization work has no source of truth to diff
against. This change captures the existing system's behavior as a set of specs
before any refactoring or migration begins.

## What Changes

- Document the existing schema and data model (users, categories, todos,
  hierarchical subtasks, settings, audit log).
- Document the `TODO_PKG` business rules: todo creation limits, completion
  rules (including the "no DONE parent with open children" invariant),
  reassignment, cancellation cascade, overdue escalation.
- Document the gamification rules: points-per-priority, streak bonuses,
  streak reset logic.
- Document trigger-driven behavior: timestamp maintenance, audit logging of
  column-level changes, and the compound trigger enforcing the parent/child
  completion invariant.
- Document authentication: username/password hashing (SHA-256), admin role
  flag, session tokens for the web UI.
- Document the PL/SQL Web Toolkit UI (`TODO_WEB` package): pages, forms, and
  navigation exposed via ORDS.
- No behavior is changed by this proposal — it is a specification baseline
  only.

## Capabilities

### New Capabilities

- `todo-management`: CRUD and lifecycle of todos, including hierarchical
  subtasks, priority, due dates, statuses, and the active-todo limit and
  parent/child completion invariants.
- `category-management`: Creation, listing, and deletion of todo categories.
- `gamification`: Points and streak accrual on todo completion.
- `audit-logging`: Column-level change tracking for todos.
- `auth`: Username/password authentication, password hashing, admin role,
  and web session management.
- `web-ui`: PL/SQL Web Toolkit pages served via ORDS for login, dashboard,
  todo list/form, categories, and audit log viewing.

### Modified Capabilities

- None (this is the first baseline; no existing specs to modify).

## Impact

- Affected code: [01_schema.sql](../../../01_schema.sql),
  [02_package.sql](../../../02_package.sql),
  [03_triggers.sql](../../../03_triggers.sql),
  [04_views.sql](../../../04_views.sql),
  [05_seed.sql](../../../05_seed.sql),
  [07_auth_migration.sql](../../../07_auth_migration.sql),
  [08_ui_support.sql](../../../08_ui_support.sql),
  [09_web_ui.sql](../../../09_web_ui.sql).
- No schema or code changes are made as part of this proposal; it is
  documentation-only, establishing specs that mirror current behavior.
