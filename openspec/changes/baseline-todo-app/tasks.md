## 1. Review Baseline Specs

- [ ] 1.1 Review `specs/todo-management/spec.md` against `01_schema.sql`, `02_package.sql`, and `03_triggers.sql` for accuracy
- [ ] 1.2 Review `specs/category-management/spec.md` against `01_schema.sql` and `08_ui_support.sql`
- [ ] 1.3 Review `specs/gamification/spec.md` against `award_points` logic in `02_package.sql`
- [ ] 1.4 Review `specs/audit-logging/spec.md` against `trg_todos_audit` in `03_triggers.sql`
- [ ] 1.5 Review `specs/user-authentication/spec.md` against `TODO_UI_AUTH` in `07_auth_migration.sql`
- [ ] 1.6 Review `specs/web-ui/spec.md` against `TODO_WEB` in `09_web_ui.sql`

## 2. Finalize

- [ ] 2.1 Run `openspec validate baseline-todo-app --strict` and fix any issues
- [ ] 2.2 Archive the change with `openspec archive baseline-todo-app` to promote these into `openspec/specs/`
