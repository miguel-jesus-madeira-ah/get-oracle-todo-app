## Context

This change is documentation-only: it captures the existing Oracle Todo
system's behavior as OpenSpec capability specs, reverse-engineered from the
numbered SQL scripts (`01_schema.sql`–`09_web_ui.sql`) and the narrative docs
(`docs/database.md`, `docs/web-ui.md`). No SQL, PL/SQL, or ORDS configuration
is modified. The main design question is how to organize a legacy system —
where business logic deliberately spans schema, package, trigger, view, and
UI layers, and where several rules are intentionally duplicated across
layers — into a coherent set of capability specs without either merging
everything into one unreadable spec or fragmenting it beyond usefulness.

## Goals / Non-Goals

**Goals:**
- Produce one spec per coherent capability, each independently readable and
  traceable back to a specific script/package/trigger/view.
- Preserve, rather than "fix," intentional duplication of business rules
  across layers (DB package, DB trigger, UI package) — each duplication is
  called out explicitly and cross-referenced between specs.
- Give every future change proposal against this project a stable baseline
  (`openspec/specs/`) to diff against.

**Non-Goals:**
- No behavior change to the SQL scripts, the demo (`06_demo.sql`), or the
  web UI.
- No attempt to resolve or de-duplicate the intentionally duplicated rules —
  that is explicitly reserved for a future modernization change.
- No spec for `create_schema_user.sql` or `docker-compose.yml` — these are
  operational/deployment concerns, not application capabilities.

## Decisions

- **Six capabilities, split by layer/concern, not by script number:**
  `todo-data-model` (schema), `todo-lifecycle` (TODO_PKG business rules),
  `todo-audit-and-integrity` (triggers), `todo-reporting-views` (views +
  pipelined function), `todo-web-auth` (auth/session), `todo-web-ui` (page
  procedures/routing). Alternative considered: one spec per SQL script
  (01–09) — rejected because scripts mix concerns (e.g. `08_ui_support.sql`
  contains both a view and a package) and because "capability" is a better
  unit of change than "migration script" for future proposals.
- **Duplicated rules are documented in the owning capability and
  cross-referenced, not merged:** e.g. the active-todo cap appears as its
  own requirement in both `todo-lifecycle` (`TODO_PKG.add_todo`) and
  `todo-web-ui` (`TODO_WEB.save`), each stating explicitly that it
  duplicates the other. Alternative considered: a single shared
  "business-rules" spec listing the rule once — rejected because the two
  enforcement points have different failure modes (`ORA-20002` exception vs.
  in-form validation error) worth spec'ing separately.
- **Oracle error codes as scenario vocabulary:** scenarios reference
  `ORA-20001`/`ORA-20002`/`ORA-20003`/`ORA-20010` directly, matching the
  `PRAGMA EXCEPTION_INIT` mappings in `TODO_PKG`, so specs stay verifiable
  against actual exception behavior rather than paraphrased error text.

## Risks / Trade-offs

- [Risk] Specs may drift from the SQL scripts if the scripts change without
  updating the baseline. → Mitigation: treat `openspec/specs/` as the
  contract; any future SQL change should go through a new OpenSpec change
  with delta specs, then be archived to update the baseline.
- [Risk] Splitting by layer means a single end-to-end flow (e.g. "complete a
  todo") is described across three specs (`todo-lifecycle`,
  `todo-audit-and-integrity`, `todo-web-ui`). → Mitigation: each spec's
  requirements explicitly cross-reference the other layers involved.
