# Oracle Todo — legacy-style database fixture

A deliberately "old enterprise" Oracle database for a Todo application, built as
a **test fixture for a database-modernization exercise**. Almost all business
logic lives **inside the database** — in a PL/SQL package and in triggers — the
way a legacy Oracle system would be built, rather than in an application layer.

There is **no application or UI code**. The database *is* the application.

Target: **Oracle Database 21c XE / Oracle Free** (runs in the standard Oracle XE
Docker image).

---

## Contents / script order

Run the scripts **in numeric order**. Each is idempotent enough to re-run
`01`→`06` from scratch (`01_schema.sql` drops and recreates everything).

| # | Script | What it creates |
|---|--------|-----------------|
| 1 | `01_schema.sql` | Sequences; `USERS`, `CATEGORIES`, `TODOS` (self-referencing `PARENT_ID`), `TODO_AUDIT`, `TODO_SETTINGS`; FKs, check constraints, indexes |
| 2 | `02_package.sql` | `TODO_PKG` — core business logic (add/complete/reassign/cancel, stats, hierarchy) |
| 3 | `03_triggers.sql` | Timestamp/key trigger, column-level audit trigger, compound trigger enforcing a rule at the DB level |
| 4 | `04_views.sql` | `VW_ACTIVE_TODOS`, `VW_USER_COMPLETION_STATS` |
| 5 | `05_seed.sql` | 5 users, 5 categories, business settings, ~30 todos (with subtasks, overdue, completed, cancelled) |
| 6 | `06_demo.sql` | Driver that exercises every rule, including the ones that should fail |

`run_all.sql` runs 01→06 in sequence.

Supporting files (not part of the numbered app scripts):

| File | Purpose |
|------|---------|
| `docker-compose.yml` | One-command run via `podman compose` / `docker compose` |
| `create_schema_user.sql` | DBA script (run as SYSTEM) that creates the `TODO_APP` schema with `CREATE VIEW` |
| `07_apex_auth_migration.sql` | APEX auth migration: `USERS.PASSWORD_HASH`/`IS_ADMIN` + `TODO_UI_AUTH` |
| `08_apex_ui_support.sql` | APEX UI support: pipelined descendants, `VW_TODO_DASHBOARD`, `TODO_UI_PKG` |
| `APEX_BUILD_SPEC.md` | Page-by-page App Builder spec for the "Todo Manager" APEX app |
| `README_APEX.md` | APEX/ORDS enablement, run order, and the UI-logic **answer key** |

### Legacy APEX UI

A legacy-style Oracle APEX UI on top of this schema is documented separately —
see **[`README_APEX.md`](./README_APEX.md)** (setup + answer key) and
**[`APEX_BUILD_SPEC.md`](./APEX_BUILD_SPEC.md)** (build recipe). Run `07` and
`08` after the base scripts, then build the app.

---

## Quick start with Compose (Podman or Docker) — DB **and** APEX UI

`docker-compose.yml` brings up the whole fixture, including the APEX UI:

| Service | Image | Role |
|---|---|---|
| `oracle` | `container-registry.oracle.com/database/free:latest` | Oracle Database **Free** (PDB `FREEPDB1`) — arm64-native |
| `apex-install` | `database/free:latest` (curl+unzip+sqlplus) | Downloads + installs **APEX** into the DB (no Oracle account), then exits |
| `ords` | `container-registry.oracle.com/database/ords:latest` | Installs **ORDS** and serves the APEX UI on 8181 |
| `runner` | `database/free:latest` (reused as sqlplus client) | Creates `TODO_APP`, runs `01-06`, then `07-08`, creates the APEX workspace |

> **Why Free, not XE 21c?** Oracle XE 21c is amd64-only and crashes under
> emulation on Apple Silicon (`PMON died` / `ORA-01034`). Free ships a native
> **arm64** image. The SQL fixture is schema-level and runs unchanged; only the
> PDB name differs (`FREEPDB1` vs `XEPDB1`).

> **Why a separate `apex-install`?** The public `ords` image installs *ORDS
> only*, and the APEX-bundled `ords-developer` image needs an authenticated
> Oracle-registry login. To keep the stack fully anonymous, `apex-install`
> downloads `apex-latest.zip` (~326 MB, no account) and runs `apexins` itself,
> serving APEX's static assets from Oracle's public CDN. It is idempotent — on
> later runs it detects APEX and exits immediately.

**Give the VM enough RAM first** (Oracle + an APEX install needs ≥ 6 GB; 3–4 GB
will OOM/crash):

```bash
podman machine stop
podman machine set --memory 8192 --cpus 4
podman machine start
```

```bash
podman compose down -v               # wipe any half-initialised volume from a prior run
podman compose up -d                 # or: podman-compose up -d / docker compose up -d
podman logs -f oracle-todo-apex-install   # watch the APEX download + install
podman logs -f oracle-todo-runner         # watch schema build + fixture + demo
```

Then open the APEX UI and build the app:

- **APEX / App Builder:** <http://localhost:8181/ords>  (ORDS listens on 8080
  inside the container; compose maps it to host 8181)
- **Workspace:** `TODO`  **User:** `DEV`  **Password:** `Todo_dev1!`
  (created by `runner`; if that step failed, create the workspace in APEX Admin
  — see `README_APEX.md`).
- **APEX Administration (INTERNAL):** <http://localhost:8181/ords/apex_admin>,
  user `ADMIN`, password `Welcome_1!` (set by `apex-install`).
- Assemble the "Todo Manager" app by following
  [`APEX_BUILD_SPEC.md`](./APEX_BUILD_SPEC.md).

> **First boot is slow.** DB image pull + init, then a ~326 MB APEX download and
> a 10–20 min `apexins` run. Give the VM ≥ 6 GB RAM. Every step is idempotent
> and gated by `depends_on`, so `up` is repeatable and won't half-build the DB.

Reset everything (including data + ORDS config):

```bash
podman compose down -v
```

Connect to the DB directly while it's up:

```bash
podman exec -it oracle-todo-db sqlplus todo_app/todo_app@//localhost:1521/FREEPDB1
```

> **DB only, no UI?** Run just `podman compose up -d oracle runner` (the base DB,
> `01-06`, is fully usable on its own) — or ignore port 8181.

---

## Running it manually against Oracle XE in Docker/Podman

### 1. Start Oracle Free / XE

Using the community `gvenzl` image (simplest):

```bash
docker run -d --name oracle-xe \
  -p 1521:1521 \
  -e ORACLE_PASSWORD=oracle \
  gvenzl/oracle-xe:21-slim

# wait until healthy
docker logs -f oracle-xe   # look for "DATABASE IS READY TO USE!"
```

(The official image `container-registry.oracle.com/database/free:latest` works
the same way; it also exposes the `FREEPDB1` pluggable database instead of
`XEPDB1`.)

The pluggable database (service name) is **`XEPDB1`** on the `gvenzl` image.

### 2. Create an application schema (recommended)

```bash
docker exec -i oracle-xe sqlplus system/oracle@//localhost:1521/XEPDB1 <<'SQL'
CREATE USER todo_app IDENTIFIED BY todo_app
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
GRANT CONNECT, RESOURCE, CREATE VIEW TO todo_app;
EXIT
SQL
```

### 3. Run the scripts

From this directory:

```bash
# copy the scripts into the container (or mount them with -v when starting it)
docker cp . oracle-xe:/scripts

docker exec -w /scripts -it oracle-xe \
  sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @run_all.sql
```

Or run them individually, in order:

```bash
sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @01_schema.sql
sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @02_package.sql
# ... 03, 04, 05 ...
sqlplus todo_app/todo_app@//localhost:1521/XEPDB1 @06_demo.sql
```

> If you connect with the **official** Free image, replace `XEPDB1` with
> `FREEPDB1`.

The demo script prints `EXPECTED FAILURE: ...` lines for the paths that are
*supposed* to be rejected — that is normal and the run completes cleanly.

---

## Intended business rules (plain English)

This section documents what the code *means to do*, so you can later compare it
against what a migration/reverse-engineering tool infers on its own. Some of
these rules are **not visible from the schema** — they live only in PL/SQL, in
trigger bodies, or as values in the `TODO_SETTINGS` table.

### Data model
- A **todo belongs to one user** and optionally to one **category**.
- A todo may have a **parent todo** (`PARENT_ID`), forming a hierarchy of
  subtasks of arbitrary depth.
- `STATUS` is one of `OPEN`, `IN_PROGRESS`, `DONE`, `CANCELLED`.
  "Active" means `OPEN` **or** `IN_PROGRESS` (this definition lives in code).
- `PRIORITY` is 1–5 (5 = highest).

### Rules enforced in `TODO_PKG` (02)
1. **Active-todo cap.** A user may have at most `MAX_ACTIVE_TODOS` active todos.
   The limit is stored in `TODO_SETTINGS` (seeded to **6**), *not* in the schema,
   so it is invisible to a schema-only reading. Enforced in `add_todo` and, for
   active items, in `reassign_todo`.
2. **Parent completion gate.** `complete_todo` refuses to mark a todo `DONE`
   while it has any non-`DONE` children (custom error `ORA-20010`).
3. **Completion cascade (gamification).** Completing a todo sets `COMPLETED_AT`
   and awards the owner points and maintains a consecutive-day **streak**:
   - points = `priority × POINTS_PER_PRIORITY` (seeded 10),
   - plus a streak bonus = `(streak_level − 1) × STREAK_BONUS` (seeded 5),
   - the streak increments only on consecutive calendar days, resets if a day
     is skipped, and does not change for multiple completions on the same day.
   All of this is implicit in `award_points`; the `USERS.total_points`,
   `current_streak`, `last_done_date` columns give no hint of the formula.
4. **Overdue escalation.** `escalate_overdue` raises the priority of every
   overdue active todo by one, capped at `MAX_PRIORITY` (seeded 5).
5. **Cancel cascade.** `cancel_todo` cancels the target todo **and its entire
   open sub-tree** (via `CONNECT BY`), but leaves already-`DONE` descendants
   alone.

### Rules enforced by triggers (03)
6. **Auto key + timestamps.** `TODOS.ID` is populated from a sequence and
   `CREATED_AT`/`UPDATED_AT` are maintained automatically; `CREATED_AT` is
   immutable after insert.
7. **Hidden audit logic.** Every insert/update/delete on `TODOS` writes
   **column-level** before/after rows to `TODO_AUDIT`, attributed to the
   "business user" set via `TODO_PKG.set_current_user` (falling back to the DB
   session user). This logic exists only in the trigger.
8. **DB-level parent gate.** The parent-completion rule (#2) is *also* enforced
   by a compound trigger, so even a raw `UPDATE ... SET STATUS='DONE'` that
   bypasses the package is rejected.

### Oracle-specific features used on purpose
- **`CONNECT BY`** hierarchical queries — `TODO_PKG.get_descendants` and
  `cancel_todo`.
- **`RANK()`** analytic function — `TODO_PKG.get_user_stats` ranks users by
  points across the whole user set.
- **Compound trigger** — to enforce rule #8 without hitting the mutating-table
  restriction.
- **Sequences** for surrogate keys (not `IDENTITY` columns), legacy-style.

---

## What the demo (`06_demo.sql`) shows

1. Sets the acting business user (for the audit trail).
2. `add_todo` success (Dave, under the cap).
3. `add_todo` **fails** — Alice is at the active cap (rule #1).
4. `complete_todo` **fails** — parent with open children (rule #2).
5. `complete_todo` succeeds after finishing the children (rules #2 + #3).
6. Raw `UPDATE ... 'DONE'` **fails** — DB-level trigger (rule #8).
7. `reassign_todo` moves a todo between users.
8. `escalate_overdue` bumps overdue priorities (rule #4).
9. `cancel_todo` cancels a todo and its sub-tree (rule #5).
10. `get_descendants` prints a `CONNECT BY` hierarchy.
11. `get_user_stats` prints the `RANK()`-based leaderboard.
12. Reads the two views and the recent `TODO_AUDIT` rows.
