## Context

The Oracle Todo app is a legacy, database-centric application: schema, business
rules, gamification, audit logging, and even the web UI all live inside the
Oracle database as PL/SQL packages, triggers, and views, exposed via ORDS. There
is currently no OpenSpec baseline, so this change captures the system's existing
behavior as specs rather than proposing new behavior. It is a documentation
exercise driven by direct inspection of the SQL scripts (01_schema.sql through
09_web_ui.sql).

## Goals / Non-Goals

**Goals:**
- Produce accurate, testable spec files for each capability currently
  implemented in the database, based strictly on the existing SQL/PLSQL code.
- Preserve the invariants enforced by triggers and package procedures (active
  todo limits, parent/child completion rule, audit trail, gamification math).
- Establish `openspec/specs/` as the source of truth other changes can diff
  against going forward.

**Non-Goals:**
- No refactoring, renaming, or behavior change to the SQL/PLSQL code.
- No new features (e.g., REST API, new auth mechanism) — only what exists today.
- No attempt to fully spec every HTML rendering detail of the PL/SQL Web
  Toolkit pages; the web-ui capability captures routes, access control, and
  page purpose, not exact markup.

## Decisions

- **Capability boundaries mirror package/trigger boundaries**: `todo-management`
  covers `TODO_PKG` + `todos` table + related triggers;
  `category-management` covers the `categories` table and its CRUD in
  `TODO_UI_PKG`/`TODO_WEB`; `gamification` isolates the points/streak logic in
  `award_points`; `audit-logging` isolates `trg_todos_audit`; `auth` covers
  `TODO_UI_AUTH` and session handling; `web-ui` covers `TODO_WEB` and the ORDS
  route table.
  - *Alternative considered*: one single `todo-app` spec. Rejected because it
    would be too large to review or diff incrementally in future changes.
- **Requirements are derived directly from code**, not aspirational behavior.
  Every SHALL statement traces to a specific procedure, trigger, or constraint
  in the SQL files.
- **Settings-driven values (MAX_ACTIVE_TODOS, POINTS_PER_PRIORITY,
  STREAK_BONUS, MAX_PRIORITY) are documented as configurable via
  `todo_settings`**, with the seeded defaults (6, 10, 5, 5) noted as current
  values rather than hard-coded requirements.

## Risks / Trade-offs

- [Risk] Specs could drift from the SQL scripts if future SQL changes aren't
  mirrored in openspec/specs. → Mitigation: treat openspec/specs as the
  contract; future SQL changes should go through an OpenSpec change with a
  delta spec.
- [Risk] The web-ui capability is UI markup/behavior baked into PL/SQL,
  making some scenarios (e.g., exact HTML) hard to spec precisely.
  → Mitigation: spec at the level of routes, access control, and outcomes,
  not pixel-level rendering.
- [Trade-off] Splitting into six capabilities increases file count but keeps
  each spec focused and independently diffable for later modernization
  changes (e.g., replacing the web UI with a modern frontend).

## Migration Plan

Not applicable — this is a documentation-only baseline. Once approved, run
`openspec archive baseline-todo-app` to promote `specs/` into
`openspec/specs/`.

## Open Questions

- None outstanding; all behavior was directly observable in the SQL scripts.
