# APEX build specification — "Todo Manager" (app 100)

## Why this is a build spec, not an `f100.sql`

A valid APEX application export (`f100.sql`) is a large machine-generated file:
thousands of `wwv_flow_api.create_*` calls carrying internal component IDs,
security tokens, and a version stamp that must match the target APEX build
**exactly**. A hand-authored one reliably fails to import (checksum/ID/version
mismatches), so per your fallback option **1(b)** this document is the precise,
page-by-page recipe to assemble the app in App Builder, and **all database
logic it references is delivered as runnable code** in
`07_apex_auth_migration.sql` and `08_apex_ui_support.sql`. Building the app from
this takes ~30–45 minutes and is deterministic.

> Every PL/SQL/JS/SQL snippet below is copy-paste ready. Page and item numbers
> are fixed so the cross-references (e.g. `P3_ID`) line up.

---

## 0. Prerequisites

Run in order first (see `README_APEX.md`):
`01`→`06` (base DB), then `07_apex_auth_migration.sql`, then
`08_apex_ui_support.sql`. Confirm these exist and are valid:

- Packages `TODO_PKG`, `TODO_UI_AUTH`, `TODO_UI_PKG`
- Function `FN_TODO_DESCENDANTS`, views `VW_ACTIVE_TODOS`,
  `VW_USER_COMPLETION_STATS`, `VW_TODO_DASHBOARD`
- `USERS.PASSWORD_HASH`, `USERS.IS_ADMIN` populated

---

## 1. Create the application

App Builder → **Create** → **New Application** (not "from file"):

| Setting | Value |
|---|---|
| Name | `Todo Manager` |
| Application ID | `100` (or let APEX assign; adjust cross-refs if so) |
| Appearance | Theme **Universal Theme (42)**, Theme Style **Vita** |
| Navigation | **Side** menu (Navigation Menu list) |
| Authentication | leave default for now (replaced in §2) |

Delete any starter pages you don't want; we define pages 1–6 + login below.

### 1a. Application Items

Shared Components → **Application Items** → create three (Session State
Protection = *Restricted: may not be set from browser*):

| Name | Purpose |
|---|---|
| `G_USERNAME` | logged-in APEX user (same as `:APP_USER`) |
| `G_USER_ID` | `USERS.ID` of the logged-in user |
| `G_IS_ADMIN` | `'Y'`/`'N'` role flag |

These are populated by the post-authentication procedure (§2).

---

## 2. Authentication scheme (custom, validates against USERS)

Shared Components → **Authentication Schemes** → Create → *Based on a
pre-configured scheme from the gallery* → **Custom**.

| Setting | Value |
|---|---|
| Name | `Todo Custom Auth` |
| Authentication Function Name | `TODO_UI_AUTH.AUTHENTICATE` |
| Post-Authentication Procedure Name | `TODO_UI_AUTH.POST_LOGIN` |

Make it the **current** scheme. `AUTHENTICATE(p_username, p_password)` returns
boolean by comparing `RAWTOHEX(STANDARD_HASH(UPPER(user)||':'||pwd,'SHA256'))`
against `USERS.PASSWORD_HASH` (only for `IS_ACTIVE='Y'`). `POST_LOGIN` fills the
three application items.

> **Seeded logins** (from `07`): `alice/alice123`, `bob/bob123`,
> `carol/carol123`, `dave/dave123`, `erin/erin123`. Admins: **alice, carol**.

---

## 3. Authorization scheme ("Admin" role)

Shared Components → **Authorization Schemes** → Create:

| Setting | Value |
|---|---|
| Name | `Admin Role` |
| Type | **PL/SQL Function Returning Boolean** |
| Body | `return nvl(v('G_IS_ADMIN'),'N') = 'Y';` |
| Evaluation point | Once per session |
| Error message | `You need the Admin role to view this page.` |

Attach to pages 5 (Categories) and 6 (Audit) — see those pages.

---

## 4. Login page (9999)

The Create-App wizard generates page **9999 – Login** wired to the current auth
scheme. Nothing custom is required; just confirm the *Login* button's process is
the built-in **Login** action pointing at `Todo Custom Auth`. Set the app's
**Home** to page `1` and the login page's post-login redirect to page `1`.

---

## 5. Page 1 — Home / Dashboard

Create **Page 1**, blank, name `Dashboard`, add to Navigation Menu (icon
`fa-dashboard`).

### 5.1 Region "My Todos" (metric cards)

- Type: **Cards**
- Source (SQL query) — three metric rows for the logged-in user:

```sql
select 'Open'    as card_title, to_char(open_count)    as card_value,
       'fa-list-ul'    as card_icon, 'u-color-1' as card_mod
  from vw_todo_dashboard where user_id = :G_USER_ID
union all
select 'Overdue', to_char(overdue_count),
       'fa-exclamation-triangle', 'u-color-9'
  from vw_todo_dashboard where user_id = :G_USER_ID
union all
select 'Done',    to_char(done_count),
       'fa-check-circle', 'u-color-15'
  from vw_todo_dashboard where user_id = :G_USER_ID
```

- Card attributes: Title = `&CARD_TITLE.`, Body/Primary = `&CARD_VALUE.`,
  Icon = `&CARD_ICON.`, CSS Classes = `&CARD_MOD.`.
- Page Items required: none beyond `G_USER_ID`.

### 5.2 Region "Team Leaderboard" (chart)

- Type: **Chart**, Chart Type **Bar**.
- Series 1 source (SQL):

```sql
select username        as label,
       done_count      as done,
       active_count    as active
  from vw_user_completion_stats
 order by total_points desc
```

- Map: Label = `LABEL`; two series **Done** (`DONE`) and **Active**
  (`ACTIVE`). (Same numbers `TODO_PKG.get_user_stats` returns; a chart region
  needs SQL, so it reads the view directly.)

### 5.3 Region "Points & Streak" (optional, classic report)

```sql
select username, total_points, current_streak, completion_pct
  from vw_user_completion_stats
 order by points_rank_placeholder  -- (or total_points desc)
```
*(Use `order by total_points desc`; the view doesn't expose the rank column.)*

---

## 6. Page 2 — Todos (Interactive Report)

Create **Page 2**, name `Todos`, add to nav (icon `fa-list`).

### 6.1 Interactive Report region "Active Todos"

- Source SQL:

```sql
select t.id,
       t.title,
       t.priority,
       t.status,
       t.due_date,
       t.owner,
       t.category,
       t.parent_title,
       t.is_overdue
  from vw_active_todos t
 order by t.priority desc, t.due_date nulls last
```

### 6.2 Page items (filters)

Create these items in a "Filters" region above the report (all optional):

| Item | Type | List of values |
|---|---|---|
| `P2_STATUS` | Select List | static: `OPEN;OPEN`, `IN_PROGRESS;IN_PROGRESS` (only active statuses appear in the view) |
| `P2_CATEGORY` | Select List | SQL: `select name d, name r from categories order by 1` |
| `P2_PRIORITY` | Select List | static `1..5` |
| `P2_OVERDUE` | Select List | static `Yes;Y`, `No;N` |

Add a **Submit** button `APPLY` (action: Submit Page). Then add report
**WHERE**-style filter by extending the region source with binds:

```sql
select t.id, t.title, t.priority, t.status, t.due_date,
       t.owner, t.category, t.parent_title, t.is_overdue
  from vw_active_todos t
 where (:P2_STATUS   is null or t.status    = :P2_STATUS)
   and (:P2_CATEGORY is null or t.category  = :P2_CATEGORY)
   and (:P2_PRIORITY is null or t.priority  = :P2_PRIORITY)
   and (:P2_OVERDUE  is null or t.is_overdue = :P2_OVERDUE)
 order by t.priority desc, t.due_date nulls last
```

Set each item's *"Page Items to Submit"* / the region's **Page Items to
Submit** = `P2_STATUS,P2_CATEGORY,P2_PRIORITY,P2_OVERDUE`.

### 6.3 Priority-based conditional formatting  *(UI logic — see answer key #3)*

Two options; do **both** for realism:

**A. Declarative IR Highlights** (Actions → Format → Highlight):
- Rule "Critical": condition `PRIORITY = 5`, Background `#FDE0E0`, Text
  `#B71C1C`, Row highlight ON.
- Rule "High": `PRIORITY = 4`, Background `#FFF3E0`.
- Rule "Overdue": condition `IS_OVERDUE = 'Y'`, Background `#FFF8E1`, Row ON.

**B. HTML expression on the `PRIORITY` column** (so it survives export/IG too):
- Column `PRIORITY` → *HTML Expression*:

```html
<span class="prio prio-#PRIORITY#">#PRIORITY#</span>
```

- Page → **Inline CSS**:

```css
.prio{display:inline-block;min-width:1.6em;text-align:center;border-radius:3px;padding:0 .3em;font-weight:bold;}
.prio-5{background:#b71c1c;color:#fff;}
.prio-4{background:#ef6c00;color:#fff;}
.prio-3{background:#fbc02d;color:#000;}
.prio-2{background:#c0ca33;color:#000;}
.prio-1{background:#9e9e9e;color:#fff;}
```

### 6.4 Row links

- Column `TITLE` → *Link* → Page `3`, set `P3_ID` = `#ID#` (edit form).
- Add a virtual/derived link column **Subtasks** → Page `4`, set `P4_ID` =
  `#ID#`.
- Add a page button **Create** (region toolbar) → link to Page `3`, clear cache
  `3`, do **not** set `P3_ID` (new todo).

---

## 7. Page 3 — Todo form (create / edit)  *(the DML entry point)*

Create **Page 3** as a **Form** page (Modal Dialog is nice), name `Todo`. Do
**not** use APEX's automatic-row-processing (we route through packages instead).
Region type: normal (static) with items below.

### 7.1 Items

| Item | Type | Notes |
|---|---|---|
| `P3_ID` | Hidden | primary key; null = new |
| `P3_USER_ID` | Hidden | default to `:G_USER_ID` |
| `P3_TITLE` | Text | required |
| `P3_CATEGORY_ID` | Select List | LOV SQL: `select name d, id r from categories order by 1`; null allowed |
| `P3_PARENT_ID` | Select List | LOV SQL below; null allowed |
| `P3_PRIORITY` | Select List / Number | static `1..5`, default 3 |
| `P3_STATUS` | Select List | static `OPEN;OPEN`,`IN_PROGRESS;IN_PROGRESS`,`DONE;DONE`,`CANCELLED;CANCELLED`; default `OPEN`. **Rendered only when `P3_ID` is not null** (new todos are always OPEN). |
| `P3_DUE_DATE` | Date Picker | |
| `P3_DESCRIPTION` | Textarea | |

`P3_PARENT_ID` LOV (a todo can't be its own parent):

```sql
select title as d, id as r
  from todos
 where user_id = :G_USER_ID
   and (:P3_ID is null or id <> :P3_ID)
 order by title
```

### 7.2 Fetch process (edit mode) — *Before Header*, PL/SQL

Condition: `P3_ID` is **not** null.

```sql
begin
  select user_id, title, category_id, parent_id, priority, status,
         due_date, description
    into :P3_USER_ID, :P3_TITLE, :P3_CATEGORY_ID, :P3_PARENT_ID, :P3_PRIORITY,
         :P3_STATUS, :P3_DUE_DATE, :P3_DESCRIPTION
    from todos
   where id = :P3_ID;
end;
```

Also a Default for `P3_USER_ID` = `:G_USER_ID` (used in create mode).

### 7.3 Buttons

- `SAVE` (region position) — action: Submit Page.
- `COMPLETE` — Submit Page, request `COMPLETE`; **Server-side condition**:
  `P3_ID is not null`.
- `CANCEL_TODO` — Submit Page, request `CANCEL`; condition `P3_ID is not null`.
- `DELETE`/close as desired (optional).

### 7.4 Validations  *(UI logic — answer key #1 & #2)*

**V1 — Max active todos** (duplicates the DB cap in `TODO_PKG.add_todo`).
Type *PL/SQL Function (returning Error Text)*; **fires only for new todos**
(Server-side condition: `P3_ID is null`); associate with the `SAVE` button:

```plsql
declare
  v_active number;
  v_max    number;
begin
  -- Read the SAME setting the database rule reads (deliberate duplication).
  select count(*) into v_active
    from todos
   where user_id = :G_USER_ID
     and status in ('OPEN','IN_PROGRESS');

  select to_number(setting_value) into v_max
    from todo_settings
   where setting_key = 'MAX_ACTIVE_TODOS';

  if v_active >= v_max then
    return 'You already have '||v_active||' active todos (limit '||v_max||
           '). Complete or cancel one before adding another.';
  end if;
  return null;
end;
```

**V2 — Parent cannot be DONE with open children** (server-side backstop that
duplicates `TODO_PKG.complete_todo` and the `trg_todos_parent_done` trigger).
Type *PL/SQL Function (returning Error Text)*, associated with `SAVE`:

```plsql
begin
  if :P3_STATUS = 'DONE'
     and todo_ui_pkg.has_open_children(:P3_ID) = 'Y' then
    return 'This todo has unfinished subtasks; it cannot be marked DONE yet.';
  end if;
  return null;
end;
```

### 7.5 Dynamic Action — client-side parent/child block  *(answer key #1)*

On the `P3_STATUS` item:
- Event **Change**, Client-side condition: *item = value* `DONE`.
- True action **Execute JavaScript Code**:

```javascript
// Ask the DB whether this todo has open children; block DONE if so.
apex.server.process(
  'HAS_OPEN_CHILDREN',
  { x01: apex.item('P3_ID').getValue() },
  { dataType: 'json',
    success: function (data) {
      if (data.open === 'Y') {
        apex.message.showErrors([{
          type: 'error', location: 'page',
          message: 'This todo has unfinished subtasks; complete them before ' +
                   'marking it DONE.'
        }]);
        apex.item('P3_STATUS').setValue('IN_PROGRESS'); // revert the choice
      }
    }
  });
```

Create the **AJAX Callback** process (Processing → Ajax Callbacks) named
`HAS_OPEN_CHILDREN`:

```plsql
begin
  apex_json.open_object;
  apex_json.write('open', todo_ui_pkg.has_open_children(apex_application.g_x01));
  apex_json.close_object;
end;
```

### 7.6 Page processes (Processing)  *(DML via packages — answer key #4)*

Order them; all **After Submit**.

**P1 — Set audit user** (runs first; ORDS pools sessions so package state must
be set per request):

```plsql
begin
  todo_pkg.set_current_user(:APP_USER);
end;
```

**P2 — Complete** — condition: *Request = `COMPLETE`*:

```plsql
begin
  todo_pkg.complete_todo(:P3_ID);
  apex_application.g_print_success_message := 'Todo completed. Nice work!';
exception
  when others then
    -- -20010 (open children), -20003 (cancelled), etc. surface here
    apex_error.add_error(
      p_message           => sqlerrm,
      p_display_location  => apex_error.c_inline_in_notification);
end;
```

**P3 — Cancel** — condition: *Request = `CANCEL`*:

```plsql
begin
  todo_pkg.cancel_todo(:P3_ID);   -- cascades to the open sub-tree
  apex_application.g_print_success_message := 'Todo (and open subtasks) cancelled.';
exception
  when others then
    apex_error.add_error(p_message => sqlerrm,
                         p_display_location => apex_error.c_inline_in_notification);
end;
```

**P4 — Save (insert or update)** — condition: *Request in `SAVE, CREATE`*:

```plsql
declare
  v_id number;
begin
  if :P3_ID is null then
    -- INSERT path: go through the package (enforces the cap, sets defaults).
    v_id := todo_pkg.add_todo(
              p_user_id     => :G_USER_ID,
              p_title       => :P3_TITLE,
              p_category_id => :P3_CATEGORY_ID,
              p_parent_id   => :P3_PARENT_ID,
              p_priority    => :P3_PRIORITY,
              p_due_date    => :P3_DUE_DATE,
              p_description => :P3_DESCRIPTION);
    :P3_ID := v_id;
  else
    -- UPDATE path: controlled procedure, never raw DML in the page.
    todo_ui_pkg.update_todo(
      p_todo_id     => :P3_ID,
      p_title       => :P3_TITLE,
      p_category_id => :P3_CATEGORY_ID,
      p_parent_id   => :P3_PARENT_ID,
      p_priority    => :P3_PRIORITY,
      p_due_date    => :P3_DUE_DATE,
      p_description => :P3_DESCRIPTION,
      p_status      => :P3_STATUS);
  end if;
exception
  when others then
    apex_error.add_error(p_message => sqlerrm,
                         p_display_location => apex_error.c_inline_in_notification);
end;
```

**Branch**: after processing, redirect to Page `2` (or close dialog) with a
success message.

---

## 8. Page 4 — Subtask view (hierarchy)

Create **Page 4**, name `Subtasks`. Item `P4_ID` (Hidden/Number, passed from
page 2).

### 8.1 Region "Header" (classic report / static)

```sql
select id, title, status, priority
  from todos
 where id = :P4_ID
```

### 8.2 Region "Descendants" (Interactive/Classic Report over the pipelined fn)

```sql
select depth,
       lpad(' ', (depth-1)*4, ' ') || title as title_indented,
       id, parent_id, title, status, priority, owner
  from table( fn_todo_descendants(:P4_ID) )
 order by rownum
```

- Show `TITLE_INDENTED` as the tree-ish label (set column *Escape special
  characters* = No and use `&nbsp;` if you want visible indent; or use a Tree
  region instead). This reuses the CONNECT BY logic from
  `TODO_PKG.get_descendants`, wrapped as a pipelined table function so a report
  region can consume it.

*(Alternative with no new object: put the CONNECT BY inline as the region SQL
using `start with id = :P4_ID connect by prior id = parent_id`.)*

---

## 9. Page 5 — Categories admin (CRUD)  *(Admin only)*

Create **Page 5**, name `Categories`, add to nav.
Set page **Authorization Scheme = `Admin Role`**.

- Region type **Interactive Grid**, editable, source:

```sql
select id, name, description, created_at
  from categories
 order by name
```

- Attributes → **Edit Enabled** = Yes. Primary key column `ID`
  (source type DB column, primary key, hidden or display-only).
- For inserts, set `ID` default to `seq_categories.nextval` (Column → Default,
  type SQL Expression: `seq_categories.nextval`), or add a simple
  *before-insert* handling. The IG's built-in **Save** performs the DML — this
  is the one page where direct declarative DML is acceptable (plain CRUD, no
  business rule).

---

## 10. Page 6 — Audit log (read-only)  *(Admin only)*

Create **Page 6**, name `Audit Log`, add to nav.
Set page **Authorization Scheme = `Admin Role`**.

- Region **Interactive Report**, read-only, source:

```sql
select a.id,
       a.todo_id,
       (select title from todos where id = a.todo_id) as todo_title,
       a.action,
       a.column_name,
       a.old_value,
       a.new_value,
       a.changed_by,
       a.changed_at
  from todo_audit a
 order by a.id desc
```

- Disable all row actions / make report read-only (no link column, no DML).

---

## 11. Navigation, theme, list

- **Theme**: Universal Theme (42), style *Vita*.
- **Navigation Menu** (Shared Components → Lists → *Desktop Navigation Menu*):

| Entry | Target | Condition |
|---|---|---|
| Dashboard | Page 1 | — |
| Todos | Page 2 | — |
| Categories | Page 5 | Authorization `Admin Role` |
| Audit Log | Page 6 | Authorization `Admin Role` |

  Set each admin entry's **Authorization Scheme** = `Admin Role` so non-admins
  never see them (defence in depth alongside the page-level auth).
- **Log out** link: use the built-in navigation-bar list entry
  (`&LOGOUT_URL.`).

---

## 12. Build order checklist

1. Create app 100 (theme, side nav).
2. Application items `G_USERNAME`, `G_USER_ID`, `G_IS_ADMIN`.
3. Authentication scheme `Todo Custom Auth` (+ post-login) → make current.
4. Authorization scheme `Admin Role`.
5. Pages 1 → 6 as above; login page 9999 auto-exists.
6. Nav menu entries + admin authorization.
7. Priority highlights (page 2) and inline CSS.
8. Dynamic action + AJAX callback (page 3).
9. Test with `alice` (admin) and `dave` (non-admin).

See `README_APEX.md` for the exhaustive answer key of UI-layer logic and which
rules duplicate the database.
