# Oracle Todo — OpenSpec Baseline Session Log

This section documents the session in which [OpenSpec](https://github.com/Fission-AI/OpenSpec)
was introduced to this legacy-style Oracle Todo project, and the resulting
baseline specs were produced.

**Agent:** GitHub Copilot &nbsp;|&nbsp; **Model:** Claude Sonnet 5

## Request

> I want to define the specs of this legacy project using openspec. I have it
> installed already and it's accessible from the command line.

## What was done

1. **Explored the existing project** to understand its shape before writing
   any specs:
   - Read [README.md](./README.md), the docker-compose setup, and the
     directory structure to confirm no `docs/` folder or existing
     `openspec/` content existed yet (only empty `openspec/specs/` and
     `openspec/changes/archive/` directories).
   - Read the numbered SQL scripts in order — [01_schema.sql](./01_schema.sql),
     [02_package.sql](./02_package.sql), [03_triggers.sql](./03_triggers.sql),
     [04_views.sql](./04_views.sql), [07_auth_migration.sql](./07_auth_migration.sql),
     [08_ui_support.sql](./08_ui_support.sql), and [09_web_ui.sql](./09_web_ui.sql) —
     to extract the actual business rules, constraints, triggers, views, and
     web UI routes directly from source.

2. **Confirmed the OpenSpec CLI** was installed and explored its command
   surface (`openspec --help`, `openspec new --help`, `openspec spec --help`,
   `openspec context --json`) to understand the `spec-driven` schema
   (proposal → design → specs → tasks) and how artifacts, dependencies, and
   output paths are resolved.

3. **Created a baseline change** to capture the legacy system as a first set
   of specs, since none existed yet:
   ```
   openspec new change baseline-todo-app
   ```

4. **Wrote the four OpenSpec artifacts** for this change, in dependency
   order, using `openspec instructions <artifact> --change baseline-todo-app --json`
   to pull the template/rules for each before writing it:
   - **`proposal.md`** — why a baseline is needed (no existing specs to
     validate future modernization work against) and the six capabilities it
     introduces.
   - **`design.md`** — rationale for splitting capabilities along the
     package/trigger/view boundaries already present in the code
     (`TODO_PKG`, `TODO_UI_PKG`, `TODO_UI_AUTH`, `TODO_WEB`, triggers, views)
     rather than by script number.
   - **`specs/*/spec.md`** — one spec per capability, each requirement
     phrased with SHALL/MUST and backed by `#### Scenario` blocks:
     - `todo-management` — todo creation, status lifecycle, hierarchical
       subtasks, reassignment, cancellation cascade, overdue escalation, the
       active-todos view, and row timestamps.
     - `category-management` — category creation/uniqueness, listing, and
       deletion.
     - `gamification` — points-per-priority, streak tracking, streak bonus,
       and last-done-date tracking.
     - `audit-logging` — column-level change audit on `todos` and the
       append-only nature of the audit trail.
     - `user-authentication` — password hashing, credential authentication,
       the admin role flag, and username→id resolution.
     - `web-ui` — session-based login/logout, the authentication gate on
       protected pages, admin-only navigation, the dashboard, todo list
       filtering, the create/edit form's business-rule enforcement, the
       complete/cancel actions, category management pages, and the audit
       log page.
   - **`tasks.md`** — a review checklist (spec-vs-source accuracy per
     capability) plus the final archive step.

5. **Validated** the change end-to-end:
   ```
   openspec validate baseline-todo-app --strict --json
   openspec status --change baseline-todo-app
   ```
   until all four artifacts were reported complete (`4/4 artifacts
   complete`) and validation passed with zero issues.

## Result

A complete OpenSpec change describing the Oracle Todo system **as it exists
today**, ready to be archived into `openspec/specs/` as the standing
baseline for all future change proposals against this project. No
application code, schema, or UI behavior was modified — this session only
added documentation under `openspec/`.

👉 **See the full output in [openspec/changes/baseline-todo-app/](./openspec/changes/baseline-todo-app/)**,
including the [proposal](./openspec/changes/baseline-todo-app/proposal.md),
[design](./openspec/changes/baseline-todo-app/design.md),
[tasks](./openspec/changes/baseline-todo-app/tasks.md), and the six
capability specs under
[specs/](./openspec/changes/baseline-todo-app/specs/).
