## 1. Review

- [ ] 1.1 Review `proposal.md` for accuracy against the current SQL scripts (01_schema.sql through 09_web_ui.sql)
- [ ] 1.2 Review `design.md` capability boundaries and confirm they match package/trigger/table groupings
- [ ] 1.3 Review each spec file (todo-management, category-management, gamification, audit-logging, auth, web-ui) against the corresponding source file for correctness and completeness

## 2. Validation

- [ ] 2.1 Run `openspec validate baseline-todo-app --strict` and fix any schema/formatting issues
- [ ] 2.2 Cross-check each requirement's scenarios trace to an observable behavior (procedure, trigger, or constraint) in the SQL source
- [ ] 2.3 Confirm no requirement introduces behavior not present in the current code (this change is baseline-only, not a feature change)

## 3. Archive

- [ ] 3.1 Archive the change with `openspec archive baseline-todo-app` to promote the six capability specs into `openspec/specs/`
- [ ] 3.2 Confirm `openspec/specs/` now contains `todo-management`, `category-management`, `gamification`, `audit-logging`, `auth`, and `web-ui` spec files
- [ ] 3.3 Update `README.md` documentation links (if applicable) to reference the new `openspec/specs/` baseline for future contributors
