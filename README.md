# Oracle Todo — OpenSpec Baseline Session Log

This README documents the session in which [OpenSpec](https://github.com/Fission-AI/OpenSpec)
was introduced to this legacy-style Oracle Todo project, and the resulting
baseline specs were produced.

**Agent:** GitHub Copilot &nbsp;|&nbsp; **Model:** Claude Sonnet 5

## Request

> I want to define the specs of this legacy project using openspec. I have it
> installed already and it's accessible from the command line.

## What was done

1. **Explored the existing project** to understand its shape before writing
   any specs:
   - Read [README.md](./README.md) (the original quick-start guide),
     [docs/database.md](./docs/database.md), and [docs/web-ui.md](./docs/web-ui.md).
   - Read the numbered SQL scripts in order — [01_schema.sql](./01_schema.sql),
     [02_package.sql](./02_package.sql), [03_triggers.sql](./03_triggers.sql),
     [04_views.sql](./04_views.sql), [07_auth_migration.sql](./07_auth_migration.sql),
     [08_ui_support.sql](./08_ui_support.sql), and [09_web_ui.sql](./09_web_ui.sql) —
     to extract the actual business rules, constraints, triggers, views, and
     web UI routes directly from source, rather than relying solely on the
     narrative docs.

2. **Initialized OpenSpec** in the workspace:
   ```
   openspec init --tools github-copilot --force
   ```
   This created the `openspec/` directory (`config.yaml`, `specs/`,
   `changes/`) and GitHub Copilot skills/commands under `.github/`, using the
   default `spec-driven` schema (proposal → design → specs → tasks).

3. **Configured project context** in [openspec/config.yaml](./openspec/config.yaml),
   describing the architecture (business logic living almost entirely inside
   the Oracle database — schema, `TODO_PKG`, triggers, views, and a PL/SQL
   Web Toolkit UI served by ORDS) and adding a rule that specs must describe
   **current** behavior, faithfully preserving intentional rule duplication
   across layers rather than "fixing" it.

4. **Created a baseline change** to capture the legacy system as a first set
   of specs, since none existed yet:
   ```
   openspec new change baseline-todo-system
   ```

5. **Wrote the four OpenSpec artifacts** for this change, in dependency
   order:
   - **`proposal.md`** — why a baseline is needed, and the six capabilities
     it introduces.
   - **`specs/*/spec.md`** — one spec per capability, each requirement
     phrased with SHALL/MUST and backed by `#### Scenario` blocks, validated
     with `openspec validate baseline-todo-system` until clean:
     - `todo-data-model` — tables, constraints, sequences, hierarchy.
     - `todo-lifecycle` — `TODO_PKG` rules (active-todo cap, parent-completion
       gate, points/streak gamification, overdue escalation, cancel cascade).
     - `todo-audit-and-integrity` — trigger-enforced behavior (auto keys/
       timestamps, column-level audit trail, DB-level parent-completion gate).
     - `todo-reporting-views` — `VW_ACTIVE_TODOS`, `VW_USER_COMPLETION_STATS`,
       `VW_TODO_DASHBOARD`, `FN_TODO_DESCENDANTS`.
     - `todo-web-auth` — password hashing, authentication, admin lookup,
       session lifecycle.
     - `todo-web-ui` — page routing, admin authorization, and the rules
       intentionally duplicated between the UI and the DB layers.
   - **`design.md`** — why the specs are split by layer/capability rather
     than by script number, and why intentional rule duplication is
     documented rather than merged away.
   - **`tasks.md`** — the breakdown of work for producing this baseline.

6. **Validated** the change end-to-end:
   ```
   openspec validate baseline-todo-system
   openspec status --change baseline-todo-system
   ```
   until all four artifacts were complete and the specs passed validation
   (every requirement uses SHALL/MUST and has at least one scenario).

## Result

A complete OpenSpec change describing the Oracle Todo system **as it exists
today**, ready to be archived into `openspec/specs/` as the standing
baseline for all future change proposals against this project.

👉 **See the full output in [openspec/changes/baseline-todo-system/](./openspec/changes/baseline-todo-system/)**,
including the [proposal](./openspec/changes/baseline-todo-system/proposal.md),
[design](./openspec/changes/baseline-todo-system/design.md),
[tasks](./openspec/changes/baseline-todo-system/tasks.md), and the six
capability specs under
[specs/](./openspec/changes/baseline-todo-system/specs/).
