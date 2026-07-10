## Why

This is a legacy Oracle Todo application used as a test fixture for a
database-modernization exercise, but it currently has no OpenSpec specs
documenting its behavior. Before any modernization work can be planned
safely, the existing business rules (encoded in PL/SQL packages, triggers,
and the PL/SQL Web Toolkit UI) need to be captured as baseline specs so
future changes can be diffed against a known, agreed contract.

## What Changes

- Document the existing schema and business rules as baseline specs (no
  behavior changes to the application itself).
- Capture todo lifecycle rules: creation, status transitions, hierarchical
  subtasks, active-todo limits, reassignment, cancellation, and overdue
  escalation.
- Capture category management rules.
- Capture the gamification model: points per priority, streak bonuses.
- Capture audit logging behavior (column-level change tracking on `todos`).
- Capture authentication/authorization rules (password hashing, admin role).
- Capture the PL/SQL Web Toolkit web UI flows and how they map to the
  underlying packages.

## Capabilities

### New Capabilities
- `todo-management`: Todo CRUD, status lifecycle, hierarchical subtasks,
  active-todo limits, reassignment, cancellation, and overdue escalation.
- `category-management`: Creating, listing, and deleting categories used to
  classify todos.
- `gamification`: Points-per-priority and streak-bonus scoring awarded when
  todos are completed.
- `audit-logging`: Column-level change history recorded for every
  insert/update/delete on `todos`.
- `user-authentication`: Username/password authentication, password hashing,
  and admin-role authorization.
- `web-ui`: The PL/SQL Web Toolkit UI (login, todo list/form, subtasks,
  categories, audit view) served via ORDS.

### Modified Capabilities
- None (no existing specs; this establishes the baseline).

## Impact

- Affected code: `01_schema.sql`, `02_package.sql` (`TODO_PKG`),
  `03_triggers.sql`, `04_views.sql`, `07_auth_migration.sql`
  (`TODO_UI_AUTH`), `08_ui_support.sql` (`TODO_UI_PKG`), `09_web_ui.sql`
  (`TODO_WEB`).
- No runtime/behavior changes — this change only adds `openspec/specs/`
  documentation for the existing system.
