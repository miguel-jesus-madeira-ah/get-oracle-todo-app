# Todo Manager — legacy APEX UI (test fixture)

An Oracle APEX application layered on the existing Todo database, built to look
and behave like a **real legacy APEX app** — including business logic that
**leaks into the UI layer** (validations, dynamic actions, page processes) and
in several places **deliberately duplicates** rules that also live in the
database. This is a test fixture for a UI-modernization exercise (APEX → Next.js
microfrontends); §4 below is the **answer key** of what a migration tool should
discover in the UI.

- **DB side:** delivered as runnable scripts (`07`, `08`).
- **APEX side:** delivered as a precise build spec — see
  [`APEX_BUILD_SPEC.md`](./APEX_BUILD_SPEC.md). (A hand-authored `f100.sql`
  export is not reliable; the spec + runnable SQL is the supported path. Once
  built, export your own `f100.sql` from App Builder for re-import.)

---

## 1. Prerequisites: enable APEX + ORDS on Oracle XE

The base DB scripts assume the `TODO_APP` schema (see the main
[`README.md`](./README.md)). APEX and ORDS must be installed and running; the
steps below are the standard enablement on 21c XE / Free. Skip any you've done.

> **Shortcut:** the project `docker-compose.yml` now does all of this for you —
> the `ords` service installs APEX + ORDS on first boot, and the `runner` runs
> `07`/`08` and creates the `TODO` workspace automatically. See the main
> README's *"Quick start with Compose"* section. Use the manual steps below only
> if you are not using Compose.

### 1.1 Install APEX into the database (once)

```bash
# download & unzip APEX (matching the version you intend to serve), then:
cd apex
sqlplus sys/oracle@//localhost:1521/XEPDB1 as sysdba <<'SQL'
@apexins.sql SYSAUX SYSAUX TEMP /i/
-- set the APEX_PUBLIC_USER / admin account:
@apxchpwd.sql
-- unlock the APEX public user and REST config:
ALTER USER APEX_PUBLIC_USER ACCOUNT UNLOCK;
@apex_rest_config.sql
EXIT
SQL
```

### 1.2 Configure & run ORDS

```bash
ords --config /etc/ords/config install \
     --db-pool default \
     --db-hostname localhost --db-port 1521 --db-servicename XEPDB1 \
     --admin-user SYS --password-stdin

ords --config /etc/ords/config serve      # serves APEX at http://localhost:8080/ords
```

APEX is then at `http://localhost:8080/ords/` (Admin Services at
`.../ords/apex_admin`).

> Using the DB-only `gvenzl/oracle-xe` image? It does **not** bundle APEX/ORDS.
> Either add them on top, or use an image/setup that includes them. The app
> itself only needs APEX + ORDS reachable against the `TODO_APP` schema.

### 1.3 Create a workspace mapped to TODO_APP

In APEX Admin Services → **Create Workspace**:
- Workspace: `TODO`, Schema: `TODO_APP` (reuse existing), admin user of your
  choice. Log in to that workspace to build/import the app.

---

## 2. Run order (relative to the existing scripts)

```
01_schema.sql              # existing base DB
02_package.sql
03_triggers.sql
04_views.sql
05_seed.sql
06_demo.sql                # optional (demo/exercise)
07_apex_auth_migration.sql # NEW: password_hash + is_admin + TODO_UI_AUTH
08_apex_ui_support.sql     # NEW: pipelined descendants, VW_TODO_DASHBOARD, TODO_UI_PKG
--- then build/import the APEX app (APEX_BUILD_SPEC.md) ---
```

Run the two new migrations as `TODO_APP`:

```bash
sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @07_apex_auth_migration.sql
sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @08_apex_ui_support.sql
```

`07` and `08` are **idempotent** (guarded column adds, `CREATE OR REPLACE`), so
re-running is safe. They do **not** modify `TODO_PKG` or any base object — only
additive changes.

## 3. Build / import the app

Follow [`APEX_BUILD_SPEC.md`](./APEX_BUILD_SPEC.md) end to end (~30–45 min). Then
optionally: App Builder → app 100 → **Export** to produce a real `f100.sql` you
can re-import elsewhere with `apex_application_install` or the UI.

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

## 4. Answer key — business logic that lives in the UI layer

This is the point of the fixture. Each item says **where** it lives in APEX,
**what** it does, and **whether it duplicates a database rule**. When you later
run a migration agent against the APEX export, compare its findings to this.

### 4.1 Authentication & session (Auth scheme + post-login)
- **Custom authentication** (`TODO_UI_AUTH.AUTHENTICATE`): validates username/
  password against `USERS`, honouring `IS_ACTIVE='Y'`. *UI-owned* (no DB
  equivalent before this migration).
- **Post-authentication procedure** (`TODO_UI_AUTH.POST_LOGIN`): derives and
  caches `G_USER_ID` and `G_IS_ADMIN` into application items. *UI-owned* — the
  username→id and admin-flag lookups are UI session state.
- **Per-request audit attribution**: page 3 process **P1** calls
  `TODO_PKG.set_current_user(:APP_USER)` before any DML, because ORDS pools DB
  sessions and package globals don't persist across requests. *UI-owned glue*
  around a DB feature (the audit trigger reads `TODO_PKG.current_app_user`).

### 4.2 Authorization (Admin role)
- **`Admin Role` authorization scheme** gates pages 5 (Categories) and 6 (Audit)
  and the matching nav entries. Logic: `G_IS_ADMIN = 'Y'`. *UI-owned*; the role
  flag itself is the new `USERS.IS_ADMIN` column.

### 4.3 Max-active-todos validation  — **DUPLICATES a DB rule**
- **Page 3, validation V1** ("Max active todos"): on insert, counts the user's
  `OPEN`/`IN_PROGRESS` todos and reads `TODO_SETTINGS.MAX_ACTIVE_TODOS`,
  rejecting the save if at/over the cap.
- **Duplicate of:** `TODO_PKG.add_todo`, which raises `ORA-20002` for the same
  condition. The UI reproduces the count logic **and** re-reads the settings
  table, so the rule now exists in two places with the threshold source shared.

### 4.4 Parent-cannot-be-DONE-with-open-children  — **DUPLICATES a DB rule (twice)**
- **Page 3, dynamic action** on `P3_STATUS` change to `DONE`: client-side JS
  calls the **AJAX callback `HAS_OPEN_CHILDREN`** (→ `TODO_UI_PKG.has_open_children`)
  and, if `Y`, shows an inline error and reverts the status select.
- **Page 3, validation V2** (server-side backstop): same check via
  `TODO_UI_PKG.has_open_children` before save.
- **Duplicate of:** `TODO_PKG.complete_todo` (`ORA-20010`) **and** the compound
  trigger `trg_todos_parent_done`. So this single rule is enforced in **four**
  layers: client JS, APEX server validation, PL/SQL package, and DB trigger.

### 4.5 "Complete" action (page process)  — wraps a DB proc, translates errors
- **Page 3 process P2** (`COMPLETE`): calls `TODO_PKG.complete_todo(:P3_ID)`,
  sets a success message on success, and on exception surfaces `SQLERRM` via
  `apex_error.add_error`. The **error-to-UI translation** is UI-owned; the
  business action and its rules are the DB's.

### 4.6 "Cancel" action (page process)  — wraps a DB proc
- **Page 3 process P3** (`CANCEL`): calls `TODO_PKG.cancel_todo`, which cascades
  the cancel to the open sub-tree. Same wrap/translate pattern. *DB-owned rule,
  UI-owned messaging.*

### 4.7 Save routing (insert vs update)  — **partly UI-owned logic**
- **Page 3 process P4**: branches on `P3_ID is null` → `TODO_PKG.add_todo`
  (insert, enforces cap) else → `TODO_UI_PKG.update_todo` (controlled update).
  The **insert/update decision** is UI logic; the `update_todo` procedure is a
  new DB helper added for the UI (the original `TODO_PKG` had no update path).
- `TODO_UI_PKG.update_todo` also re-checks "a todo can't be its own parent"
  (`ORA-20003`), which the schema constraint `ck_todos_no_self` already enforces
  — another small duplication.

### 4.8 Priority conditional formatting  — **presentation logic in the UI**
- **Page 2 IR**: highlight rules (`PRIORITY = 5` critical, `= 4` high,
  `IS_OVERDUE = 'Y'` overdue) **and** an HTML-expression + inline CSS badge on
  the `PRIORITY` column. Pure UI; the "overdue" concept mirrors
  `VW_ACTIVE_TODOS.IS_OVERDUE` (a DB-computed flag) but the colour thresholds
  are UI-only.

### 4.9 Report filtering  — UI-owned
- **Page 2** status/category/priority/overdue filters are bind-variable
  predicates in the region SQL. UI-owned querying; no business rule.

### 4.10 Dashboard aggregation  — reads DB views
- **Page 1** cards read `VW_TODO_DASHBOARD` (per-user open/overdue/done); the
  chart reads `VW_USER_COMPLETION_STATS`. The "current user" scoping via
  `G_USER_ID` is UI session state; the aggregation is DB-owned.

### 4.11 Categories CRUD  — direct declarative DML (the exception)
- **Page 5** Interactive Grid does built-in row DML on `CATEGORIES`. This is the
  one place with no package indirection — plain CRUD, no business rule — kept
  intentionally to contrast with the package-routed Todo DML.

### Summary: rules duplicated between UI and DB

| Rule | UI location(s) | DB location(s) |
|---|---|---|
| Max active todos per user | page 3 validation V1 (reads `TODO_SETTINGS`) | `TODO_PKG.add_todo` (ORA-20002) |
| Parent not DONE w/ open children | page 3 DA (JS + AJAX), validation V2 | `TODO_PKG.complete_todo` (ORA-20010), trigger `trg_todos_parent_done` |
| Todo can't be its own parent | `TODO_UI_PKG.update_todo` (ORA-20003) | constraint `ck_todos_no_self` |
| "Overdue" flag / emphasis | page 2 highlight + CSS | `VW_ACTIVE_TODOS.IS_OVERDUE` |
| Active = OPEN/IN_PROGRESS | page 3 V1 count, page 2 filters | `TODO_PKG.count_active`, views |

Rules **only** in the UI: custom auth, admin authorization, save insert/update
routing, error-message translation, priority colour thresholds, dashboard user
scoping.

Rules still **only** in the DB (the UI never reimplements them — a migration
must preserve the DB calls): the points/streak gamification cascade in
`TODO_PKG.complete_todo`/`award_points`, overdue **priority escalation**
(`TODO_PKG.escalate_overdue`), cancel **sub-tree cascade**, and the full
column-level **audit trail** trigger.
