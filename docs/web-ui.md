# Todo Manager — legacy PL/SQL Web Toolkit UI (test fixture)

A deliberately old-school Oracle web UI layered on the existing Todo database.
Instead of APEX, it uses the **PL/SQL Web Toolkit** (`htp`/`htf`/`owa_util`/
`owa_cookie`) — the way Oracle shops built web apps before APEX: PL/SQL packages
*emit HTML*, and a gateway maps URLs to procedures. Here the gateway is **ORDS**
(RESTful `source_type_plsql` handlers), so the UI needs **only the database +
ORDS — no APEX**.

Like a real legacy app, business logic **leaks into the UI layer** and in several
places **deliberately duplicates** rules that also live in the database. This is
a test fixture for a UI-modernization exercise; §4 below is the **answer key** of
what a migration tool should discover in the UI.

- **DB side:** `07_auth_migration.sql` (auth) + `08_ui_support.sql` (UI-support
  objects).
- **UI side:** `09_web_ui.sql` — the `TODO_WEB` package (one procedure per page)
  plus the ORDS module `todo.ui`. It is all runnable SQL; there is no separate
  export to import.

---

## 1. Prerequisites: ORDS on Oracle Free/XE (no APEX)

The base DB scripts assume the `TODO_APP` schema (see the main
[`README.md`](../README.md)). ORDS must be installed and running against the same
database.

> **Shortcut:** the project `docker-compose.yml` does all of this for you — the
> `ords` service installs ORDS on first boot, and the `runner` runs `07`/`08`/`09`
> automatically. See the main README's *"Quick start with Compose"* section. Use
> the manual steps below only if you are not using Compose.

`09_web_ui.sql` itself REST-enables the schema and defines the URL routes via the
`ORDS` PL/SQL API (`ORDS.ENABLE_SCHEMA`, `ORDS.DEFINE_MODULE`/`DEFINE_TEMPLATE`/
`DEFINE_HANDLER`), so once ORDS is installed you do not configure any routes by
hand — just run the script.

---

## 2. Run order (relative to the existing scripts)

```
01_schema.sql          # existing base DB
02_package.sql
03_triggers.sql
04_views.sql
05_seed.sql
06_demo.sql            # optional (demo/exercise)
07_auth_migration.sql  # password_hash + is_admin + TODO_UI_AUTH
08_ui_support.sql      # pipelined descendants, VW_TODO_DASHBOARD, TODO_UI_PKG
09_web_ui.sql          # TODO_WEB pages + ORDS routes  (needs ORDS installed)
```

`run_all.sql` runs `01–08`. Run `09` separately once ORDS is up:

```bash
sqlplus todo_app/todo_app@//localhost:1521/FREEPDB1 @run_all.sql
sqlplus todo_app/todo_app@//localhost:1521/FREEPDB1 @09_web_ui.sql
```

All three migrations are **idempotent** (guarded column adds, `CREATE OR
REPLACE`, and `09` deletes+redefines its ORDS module), so re-running is safe.
They do **not** modify `TODO_PKG` or any base object — only additive changes.

Then open: **<http://localhost:8181/ords/todo/ui/home>** (redirects to the login
page if you have no session).

### Seeded logins

| Username | Password | Role |
|---|---|---|
| `alice` | `alice123` | **Admin** |
| `carol` | `carol123` | **Admin** |
| `bob`   | `bob123`   | user |
| `dave`  | `dave123`  | user |
| `erin`  | `erin123`  | user |

Passwords are stored as `RAWTOHEX(STANDARD_HASH(UPPER(username)||':'||password,
'SHA256'))` in `USERS.PASSWORD_HASH`. (Intentionally weak/legacy: no bcrypt, no
work factor — flag it in the modernization.)

---

## 3. How the UI is wired

- **Pages are procedures.** Each URL under `/ords/todo/ui/` maps to a `TODO_WEB`
  procedure that writes HTML with `htp.p(...)`. Layout/CSS live in `page_head`/
  `page_foot`; there is no template engine.
- **Sessions are cookie-based, validated server-side.** `do_login` verifies the
  credentials, inserts a row into `TODO_WEB_SESSIONS` (token, user id, username,
  admin flag, 8-hour expiry), and sets a `TODO_SESS` cookie. Every page calls the
  private `ctx` function, which looks the token up in that table; an expired or
  missing token → redirect to `login`. `logout` deletes the row and expires the
  cookie. (ORDS pools DB sessions, so nothing may be kept in package globals
  between requests — the session table is the source of truth.)

---

## 4. Answer key — business logic that lives in the UI layer

This is the point of the fixture. Each item says **where** it lives in `TODO_WEB`,
**what** it does, and **whether it duplicates a database rule**.

### 4.1 Authentication & session
- **Custom authentication** (`TODO_WEB.do_login` → `TODO_UI_AUTH.authenticate`):
  validates username/password against `USERS`, honouring `IS_ACTIVE='Y'`.
  *UI-owned* (no DB equivalent before this migration).
- **Session derivation** (`do_login`): on success, resolves the username to its
  `USERS.ID` and `IS_ADMIN` flag and stores them in the `TODO_WEB_SESSIONS` row.
  Every subsequent page reads that row via `ctx`. *UI-owned* — the id/admin
  lookup and its caching are UI session state (this replaces what an APEX
  post-authentication procedure + application items would do).
- **Per-request audit attribution**: `save`/`complete`/`cancel` call
  `TODO_PKG.set_current_user(v.username)` before any DML, because ORDS pools DB
  sessions and package globals don't persist across requests. *UI-owned glue*
  around a DB feature (the audit trigger reads `TODO_PKG.current_app_user`).

### 4.2 Authorization (Admin role)
- The admin-only pages check `v.is_admin = 'Y'` in-line before doing anything:
  `category_list`, `category_save`, `category_delete`, and `audit`. The nav bar
  (`page_head`) also hides the Categories/Audit links for non-admins. *UI-owned*;
  the role flag itself is the new `USERS.IS_ADMIN` column.

### 4.3 Max-active-todos validation — **DUPLICATES a DB rule**
- **`TODO_WEB.save` (insert branch)**: before creating a todo, it counts the
  user's active todos (`TODO_UI_PKG.active_todo_count`) and reads the cap
  (`TODO_UI_PKG.max_active_todos`, which reads `TODO_SETTINGS.MAX_ACTIVE_TODOS`),
  rejecting the save with a form error if at/over the cap.
- **Duplicate of:** `TODO_PKG.add_todo`, which raises `ORA-20002` for the same
  condition. The UI reproduces the count logic **and** re-reads the settings
  table, so the rule now exists in two places with the threshold source shared.

### 4.4 Parent-cannot-be-DONE-with-open-children — **DUPLICATES a DB rule (twice)**
- **`TODO_WEB.save` (update branch)**: if the new status is `DONE`, it calls
  `TODO_UI_PKG.has_open_children` first and re-renders the form with an error if
  any child is unfinished.
- **Duplicate of:** `TODO_PKG.complete_todo` (`ORA-20010`) **and** the compound
  trigger `trg_todos_parent_done`. So this single rule is enforced in **three**
  layers: the web page, the PL/SQL package, and the DB trigger.

### 4.5 "Complete" action — wraps a DB proc, translates errors
- **`TODO_WEB.complete`**: calls `TODO_PKG.complete_todo(p_id)`, redirects with a
  success message, and on exception surfaces `SQLERRM` as a redirect message. The
  **error-to-UI translation** is UI-owned; the business action and its rules are
  the DB's.

### 4.6 "Cancel" action — wraps a DB proc
- **`TODO_WEB.cancel`**: calls `TODO_PKG.cancel_todo`, which cascades the cancel
  to the open sub-tree. Same wrap/translate pattern. *DB-owned rule, UI-owned
  messaging.*

### 4.7 Save routing (insert vs update) — **partly UI-owned logic**
- **`TODO_WEB.save`** branches on `p_id IS NULL` → `TODO_PKG.add_todo` (insert,
  enforces cap) else → `TODO_UI_PKG.update_todo` (controlled update). The
  **insert/update decision** is UI logic; `update_todo` is a DB helper added for
  the UI (the original `TODO_PKG` had no update path).
- `TODO_UI_PKG.update_todo` also re-checks "a todo can't be its own parent"
  (`ORA-20003`), which the schema constraint `ck_todos_no_self` already enforces
  — another small duplication.

### 4.8 Priority conditional formatting — presentation logic in the UI
- **`list_todos` / `subtasks`**: the `prio_pill` helper renders the priority as a
  coloured badge (CSS classes `p1`..`p5`), and overdue rows get the `overdue`
  row class / red due-date. Pure UI; the "overdue" concept mirrors
  `VW_ACTIVE_TODOS.IS_OVERDUE` (a DB-computed flag) but the colours are UI-only.

### 4.9 Report filtering — UI-owned
- **`list_todos`** renders a GET filter form (status/category/priority/overdue)
  and applies the selections as bind-variable predicates over `VW_ACTIVE_TODOS`.
  UI-owned querying; no business rule.

### 4.10 Dashboard aggregation — reads DB views
- **`home`** reads `VW_TODO_DASHBOARD` (per-user open/overdue/done cards) and
  `VW_USER_COMPLETION_STATS` (leaderboard, ranked). The "current user" scoping
  via the session `user_id` is UI session state; the aggregation is DB-owned.

### 4.11 Categories CRUD — direct DML (the exception)
- **`category_save` / `category_delete`** do plain `INSERT`/`UPDATE`/`DELETE` on
  `CATEGORIES`. This is the one place with no package indirection — plain CRUD,
  no business rule — kept intentionally to contrast with the package-routed Todo
  DML.

### Summary: rules duplicated between UI and DB

| Rule | UI location(s) | DB location(s) |
|---|---|---|
| Max active todos per user | `TODO_WEB.save` insert branch (reads `TODO_SETTINGS`) | `TODO_PKG.add_todo` (ORA-20002) |
| Parent not DONE w/ open children | `TODO_WEB.save` update branch (`has_open_children`) | `TODO_PKG.complete_todo` (ORA-20010), trigger `trg_todos_parent_done` |
| Todo can't be its own parent | `TODO_UI_PKG.update_todo` (ORA-20003) | constraint `ck_todos_no_self` |
| "Overdue" flag / emphasis | `list_todos` row class + `prio_pill` CSS | `VW_ACTIVE_TODOS.IS_OVERDUE` |
| Active = OPEN/IN_PROGRESS | `save` active count, `list_todos` filters | `TODO_PKG.count_active`, views |

Rules **only** in the UI: custom auth, admin authorization, save insert/update
routing, error-message translation, priority colour thresholds, dashboard user
scoping.

Rules still **only** in the DB (the UI never reimplements them — a migration must
preserve the DB calls): the points/streak gamification cascade in
`TODO_PKG.complete_todo`/`award_points`, overdue **priority escalation**
(`TODO_PKG.escalate_overdue`), cancel **sub-tree cascade**, and the full
column-level **audit trail** trigger.
