## Context

The Oracle Todo app is a deliberately legacy-style system: all business
logic lives in PL/SQL (packages + triggers), and the web UI is server-rendered
PL/SQL Web Toolkit (PL/SQL calling `htp`/`owa_util`) served through ORDS. It
is used as a fixture for a database-modernization exercise, so an accurate
baseline of current behavior matters more than idealized design.

There are currently no OpenSpec specs for this repo. This change only adds
documentation (`openspec/specs/`); it does not alter any SQL, package, or UI
code.

## Goals / Non-Goals

**Goals:**
- Produce one spec per capability (todo-management, category-management,
  gamification, audit-logging, user-authentication, web-ui) that accurately
  reflects the behavior implemented in the numbered SQL scripts.
- Make requirements testable (scenario per behavior) so future refactors or
  modernization changes can be validated against them.
- Keep spec boundaries aligned with the actual package/trigger boundaries in
  the code (`TODO_PKG`, `TODO_UI_PKG`, `TODO_UI_AUTH`, `TODO_WEB`, triggers,
  views) so specs map cleanly back to source files.

**Non-Goals:**
- Changing any application behavior, schema, or UI.
- Specifying non-functional/performance characteristics.
- Specifying the ORDS/ORDS-module-mapping configuration in detail (only
  referenced as the transport for `web-ui`).

## Decisions

- **One capability per script/package cluster**: `todo-management` maps to
  `TODO_PKG` + `03_triggers.sql` (parent/child completion trigger) +
  `04_views.sql` (active todos view); `gamification` is split out from
  `todo-management` because it's an independently testable concern (points/
  streaks) even though it's triggered from `complete_todo`.
- **Audit logging as its own capability**: `trg_todos_audit` is orthogonal to
  the todo lifecycle rules and is easiest to specify/test independently.
- **Auth split from web-ui**: `user-authentication` covers `TODO_UI_AUTH`
  (hashing, credential check, admin flag) as a capability usable outside the
  UI; `web-ui` covers session/cookie handling and page flows in `TODO_WEB`.
- Use SHALL-based requirement language throughout, one scenario per distinct
  behavior/edge case observed in the code (e.g., error paths for
  `-20001`/`-20002`/`-20003`/`-20010`).

## Risks / Trade-offs

- [Risk] Baseline specs might over- or under-specify edge cases not obvious
  from reading SQL alone → Mitigation: scenarios are derived directly from
  explicit `RAISE_APPLICATION_ERROR` / `CHECK` constraint / trigger logic in
  the scripts, not inferred behavior.
- [Risk] Future schema changes could drift from these specs → Mitigation:
  specs live in `openspec/specs/` and should be updated via new OpenSpec
  changes whenever the SQL changes.
