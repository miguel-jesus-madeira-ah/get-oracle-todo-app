# Oracle Todo — OpenSpec Baseline Session Log

This README documents the session in which [OpenSpec](https://github.com/Fission-AI/OpenSpec)
was used to define the specs of this legacy-style Oracle Todo project, and the
resulting baseline specs were produced.

**Agent:** GitHub Copilot &nbsp;|&nbsp; **Model:** Claude Sonnet 5

## Request

> I want to define the specs of this legacy project using openspec. There's
> openspec skills in the .github folder. Use those.

## What was done

1. **Explored the existing project** to understand its shape before writing
   any specs:
   - Read the original [README.md](./README.md) quick-start guide.
   - Read the numbered SQL scripts in order — [01_schema.sql](./01_schema.sql),
     [02_package.sql](./02_package.sql), [03_triggers.sql](./03_triggers.sql),
     [04_views.sql](./04_views.sql), [05_seed.sql](./05_seed.sql),
     [07_auth_migration.sql](./07_auth_migration.sql),
     [08_ui_support.sql](./08_ui_support.sql), and [09_web_ui.sql](./09_web_ui.sql) —
     to extract the actual tables, constraints, triggers, views, and web UI
     routes directly from source, rather than relying on a narrative
     description.

2. **Used the existing OpenSpec change scaffold** already present in the
   workspace at [openspec/changes/baseline-todo-app/](./openspec/changes/baseline-todo-app/),
   checking progress with:
   ```
   openspec status --change baseline-todo-app --json
   openspec instructions <artifact-id> --change baseline-todo-app --json
   ```
   to pull the schema-defined template and rules for each artifact
   (`proposal` → `design` → `specs` → `tasks`) before writing it.

3. **Wrote the four OpenSpec artifacts** for this change, in dependency
   order:
   - **`proposal.md`** — why a baseline is needed, and the six capabilities
     it introduces.
   - **`design.md`** — why the specs are split one-per-capability (mirroring
     the package/trigger/table boundaries in the SQL) rather than lumped into
     a single spec, plus risks and an archive-based migration plan.
   - **`specs/*/spec.md`** — one spec per capability, each requirement
     phrased with SHALL/MUST and backed by `#### Scenario` blocks:
     - `todo-management` — `TODO_PKG` rules (active-todo cap, parent/child
       completion gate, reassignment, cancel cascade, overdue escalation,
       timestamp maintenance).
     - `category-management` — unique category names, admin-only access,
       FK-protected deletes.
     - `gamification` — points-per-priority and consecutive-day streak
       bonus math in `award_points`.
     - `audit-logging` — column-level change tracking in `trg_todos_audit`
       and admin-only audit log viewing.
     - `auth` — password hashing (`TODO_UI_AUTH`), admin role flag, and
       token-based web session lifecycle.
     - `web-ui` — `TODO_WEB` page routing, access control, and the ORDS
       route table exposing it.
   - **`tasks.md`** — review, validate, and archive steps for this
     documentation-only baseline.

4. **Validated** the change end-to-end:
   ```
   openspec status --change baseline-todo-app
   openspec validate baseline-todo-app --strict
   ```
   until all four artifacts were complete and the specs passed strict
   validation.

## Result

A complete OpenSpec change describing the Oracle Todo system **as it exists
today**, ready to be archived into `openspec/specs/` as the standing
baseline for all future change proposals against this project.

👉 **See the full output in [openspec/changes/baseline-todo-app/](./openspec/changes/baseline-todo-app/)**,
including the [proposal](./openspec/changes/baseline-todo-app/proposal.md),
[design](./openspec/changes/baseline-todo-app/design.md),
[tasks](./openspec/changes/baseline-todo-app/tasks.md), and the six
capability specs under
[specs/](./openspec/changes/baseline-todo-app/specs/).
