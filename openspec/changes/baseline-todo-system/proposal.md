## Why

The Oracle Todo project is a legacy-style application whose business logic
lives almost entirely inside the database (PL/SQL packages, triggers, and a
PL/SQL Web Toolkit UI) with no prior spec documentation beyond narrative docs
(`docs/database.md`, `docs/web-ui.md`). Before any modernization work can
happen, the system's current behavior needs to be captured as a structured,
reviewable baseline spec set — reverse-engineered from the SQL scripts
(`01_schema.sql` through `09_web_ui.sql`) — so future changes can be proposed
as diffs against a known-good baseline instead of against scattered SQL and
markdown.

## What Changes

- Document the existing data model, constraints, and hierarchy rules as a
  `todo-data-model` spec.
- Document the core business rules enforced by `TODO_PKG` (active-todo cap,
  parent-completion gate, points/streak gamification, overdue escalation,
  cancel cascade) as a `todo-lifecycle` spec.
- Document the DB-enforced audit trail and integrity triggers as a
  `todo-audit-and-integrity` spec.
- Document the reporting views (`VW_ACTIVE_TODOS`, `VW_USER_COMPLETION_STATS`,
  `VW_TODO_DASHBOARD`) as a `todo-reporting-views` spec.
- Document authentication and session handling (`TODO_UI_AUTH`,
  `TODO_WEB_SESSIONS`, login/logout) as a `todo-web-auth` spec.
- Document the PL/SQL Web Toolkit UI pages, routing, authorization, and the
  rules it deliberately duplicates from the DB layer as a `todo-web-ui` spec.
- No behavior is being changed — this captures the system **as it exists
  today**. No code changes to the SQL scripts are made by this change.

## Capabilities

### New Capabilities
- `todo-data-model`: Tables, constraints, sequences, and the todo hierarchy
  (users, categories, todos, parent/child, todo_settings, todo_audit).
- `todo-lifecycle`: Business rules enforced by `TODO_PKG` — add/complete/
  reassign/cancel, active-todo cap, parent-completion gate, points/streak
  gamification, overdue escalation, cancel cascade.
- `todo-audit-and-integrity`: Trigger-enforced behavior — auto keys/
  timestamps, column-level audit logging, DB-level parent-completion gate
  (compound trigger), immutability of `CREATED_AT`.
- `todo-reporting-views`: `VW_ACTIVE_TODOS`, `VW_USER_COMPLETION_STATS`,
  `VW_TODO_DASHBOARD` and the analytic queries (`RANK()`, `CONNECT BY`)
  behind them.
- `todo-web-auth`: Credential storage/verification (`TODO_UI_AUTH`), login/
  logout flow, cookie-based session table (`TODO_WEB_SESSIONS`), session
  expiry, admin flag propagation.
- `todo-web-ui`: `TODO_WEB` pages (home, list, save, complete, cancel,
  category CRUD, audit), ORDS routing, admin-only authorization, and the
  rules intentionally duplicated between the UI and the DB (active-todo cap,
  parent-completion gate, self-parent check).

### Modified Capabilities
_(none — this is the initial baseline; no existing specs precede it)_

## Impact

- **Affected code:** none (documentation-only baseline); source of truth
  remains `01_schema.sql`–`09_web_ui.sql`, `docs/database.md`,
  `docs/web-ui.md`.
- **Affected systems:** establishes `openspec/specs/` as the reference for
  all future change proposals against this project.
- **Dependencies:** none.
