## ADDED Requirements

### Requirement: PL/SQL Web Toolkit page routing
`TODO_WEB` SHALL expose one procedure per page (`login`, `do_login`,
`logout`, `home`, `list_todos`, `todo_form`, `save`, `complete`, `cancel`,
`subtasks`, `category_list`, `category_save`, `category_delete`, `audit`),
each emitting full HTML via `htp.p`/`htf`, routed by ORDS URL templates under
`/ords/todo/ui/` — there is no separate template engine or application tier.

#### Scenario: Unauthenticated access redirects to login
- **WHEN** any authenticated page procedure (e.g. `home`, `list_todos`,
  `todo_form`, `subtasks`) is invoked without a valid session
- **THEN** the procedure SHALL redirect (HTTP 302) to `login` instead of
  rendering its content

### Requirement: Admin-only pages and navigation
`category_list`, `category_save`, `category_delete`, and `audit` SHALL check
`is_admin = 'Y'` from the session context before performing any action, and
`page_head`'s navigation bar SHALL hide the "Categories" and "Audit Log"
links for non-admin users. This authorization logic is UI-owned; there is no
DB-level grant/role enforcing it.

#### Scenario: Non-admin cannot reach admin pages
- **WHEN** a logged-in user whose session `is_admin <> 'Y'` invokes
  `category_list`, `category_save`, `category_delete`, or `audit`
- **THEN** the page SHALL refuse the admin-only action (per the current
  in-page check) rather than performing it

#### Scenario: Nav bar hides admin links for non-admins
- **WHEN** `page_head` renders the top navigation for a session with
  `is_admin <> 'Y'`
- **THEN** the "Categories" and "Audit Log" links SHALL NOT be rendered

### Requirement: Max-active-todos duplicated in the UI
`TODO_WEB.save`'s insert branch SHALL independently count the acting user's
active todos via `TODO_UI_PKG.active_todo_count` and compare against
`TODO_UI_PKG.max_active_todos` (which re-reads `TODO_SETTINGS`), rejecting
the save with an in-form error before ever calling `TODO_PKG.add_todo`. This
duplicates the cap already enforced by `TODO_PKG.add_todo` (`ORA-20002`; see
`todo-lifecycle` capability) — the same threshold, checked twice.

#### Scenario: UI blocks the save before the DB layer is even called
- **WHEN** `save` is invoked with `p_id IS NULL` (create) and the acting
  user's active-todo count is already `>= max_active_todos`
- **THEN** the form SHALL be re-rendered with the error "You already have
  {n} active todos (limit {max})." and `TODO_PKG.add_todo` SHALL NOT be
  invoked

### Requirement: Parent-completion gate duplicated in the UI
`TODO_WEB.save`'s update branch SHALL check `TODO_UI_PKG.has_open_children`
before allowing a status change to `DONE`, re-rendering the form with an
error if the todo has open children. This duplicates the same rule already
enforced by `TODO_PKG.complete_todo` (`ORA-20010`) and by the DB trigger
`TRG_TODOS_PARENT_DONE` (see `todo-lifecycle` and `todo-audit-and-integrity`
capabilities) — the rule exists in three layers total.

#### Scenario: UI blocks a DONE update with open children
- **WHEN** `save` is invoked with a non-NULL `p_id` (update), `p_status =
  'DONE'`, and `TODO_UI_PKG.has_open_children` returns `'Y'` for that todo
- **THEN** the form SHALL be re-rendered with the error "This todo has
  unfinished subtasks; it cannot be DONE yet." and no update SHALL be
  performed

### Requirement: Save routing between insert and update
`TODO_WEB.save` SHALL route to `TODO_PKG.add_todo` when `p_id IS NULL`
(create) and to `TODO_UI_PKG.update_todo` when `p_id` is supplied (update);
this insert/update decision is UI-owned, since `TODO_PKG` originally exposed
no generic update path.

#### Scenario: Create path calls add_todo
- **WHEN** `save` is invoked with `p_id IS NULL`
- **THEN** it SHALL call `TODO_PKG.add_todo` and on success redirect to
  `todos` with the message "Todo created."

#### Scenario: Update path calls TODO_UI_PKG.update_todo
- **WHEN** `save` is invoked with a non-NULL `p_id`
- **THEN** it SHALL call `TODO_UI_PKG.update_todo` and on success redirect to
  `todos` with the message "Todo updated."

### Requirement: Self-parent check duplicated in TODO_UI_PKG
`TODO_UI_PKG.update_todo` SHALL re-check that `p_parent_id <> p_todo_id`,
raising `ORA-20003` if violated — duplicating the schema-level constraint
`CK_TODOS_NO_SELF` (see `todo-data-model` capability).

#### Scenario: Update rejects self-parenting before hitting the constraint
- **WHEN** `update_todo` is called with `p_parent_id = p_todo_id`
- **THEN** it SHALL raise `ORA-20003` without issuing the UPDATE that would
  otherwise be caught by `CK_TODOS_NO_SELF`

### Requirement: Action wrapping and error translation
`TODO_WEB.complete` and `TODO_WEB.cancel` SHALL call the corresponding
`TODO_PKG` procedure (`complete_todo`, `cancel_todo`), attribute the action
to the session's username via `TODO_PKG.set_current_user` first, and on
success redirect to `todos` with a success message; on any exception they
SHALL redirect to `todos` surfacing `SQLERRM` as the message instead of
propagating the error. The underlying business rules and cascades remain
entirely DB-owned; only the error-to-message translation is UI-owned.

#### Scenario: Complete action success message
- **WHEN** `complete` is called for a todo that can be completed
- **THEN** `TODO_PKG.complete_todo` SHALL be called and the user SHALL be
  redirected to `todos` with the message "Todo completed. Nice work!"

#### Scenario: Complete action surfaces the DB error text
- **WHEN** `complete` is called for a todo that `TODO_PKG.complete_todo`
  rejects (e.g. `ORA-20010` for open children)
- **THEN** the user SHALL be redirected to `todos` with `SQLERRM` as the
  message, rather than an unhandled exception

#### Scenario: Cancel action cascades via the DB and reports success
- **WHEN** `cancel` is called for a todo with open subtasks
- **THEN** `TODO_PKG.cancel_todo` SHALL be called (cascading to the open
  sub-tree) and the user SHALL be redirected to `todos` with the message
  "Todo (and open subtasks) cancelled."

### Requirement: Per-request audit attribution
`save`, `complete`, and `cancel` SHALL call
`TODO_PKG.set_current_user(v.username)` before any DML that could trigger
`TRG_TODOS_AUDIT`, because ORDS pools database sessions and PL/SQL package
globals do not persist across requests; without this call, audit rows would
be attributed to the pooled DB session user instead of the acting web user.

#### Scenario: Audit attributes changes to the logged-in user, not the pool
- **WHEN** a logged-in user saves, completes, or cancels a todo through the
  web UI
- **THEN** the resulting `TODO_AUDIT.CHANGED_BY` values SHALL equal that
  user's username, not the ORDS/database connection-pool session user

### Requirement: Priority and overdue presentation
`list_todos` and `subtasks` SHALL render priority as a coloured pill
(CSS classes `p1`..`p5` via the `prio_pill` helper) and give overdue rows a
distinct row style (`overdue` CSS class, red-highlighted due date). This is
pure presentation logic with no business meaning; the underlying "overdue"
concept is the DB-computed `VW_ACTIVE_TODOS.IS_OVERDUE` flag.

#### Scenario: Overdue row gets the overdue CSS class
- **WHEN** `list_todos` renders a row where `VW_ACTIVE_TODOS.IS_OVERDUE = 'Y'`
- **THEN** the `<tr>` SHALL include `class="overdue"` and the due date SHALL
  be bolded in red

### Requirement: Report filtering over the active-todos view
`list_todos` SHALL render a GET filter form (status, category, priority,
overdue-only) and apply the selected values as bind-variable predicates over
`VW_ACTIVE_TODOS`, with `NULL`/unset filters passing through unfiltered
(`OR` short-circuit pattern). This is UI-owned querying with no business
rule attached.

#### Scenario: No filters selected shows all active todos
- **WHEN** `list_todos` is invoked with all filter parameters NULL
- **THEN** every row of `VW_ACTIVE_TODOS` SHALL be returned, ordered by
  `priority DESC, due_date NULLS LAST, id`

#### Scenario: Combining filters narrows the result set
- **WHEN** `list_todos` is invoked with both `p_status` and `p_priority` set
- **THEN** only rows matching both filters SHALL be returned

### Requirement: Dashboard aggregation
`home` SHALL read `VW_TODO_DASHBOARD` for the logged-in user's open/overdue/
done counts and `VW_USER_COMPLETION_STATS` (re-ranked with `RANK()`) for the
team leaderboard. The "current user" scoping is UI session state; the
aggregation itself is DB-owned.

#### Scenario: Dashboard shows only the logged-in user's counts
- **WHEN** `home` is rendered for a logged-in user
- **THEN** the open/overdue/done cards SHALL reflect only that user's row in
  `VW_TODO_DASHBOARD` (filtered by `user_id`)

#### Scenario: Leaderboard is visible to all logged-in users
- **WHEN** `home` is rendered for any logged-in user (admin or not)
- **THEN** the full team leaderboard from `VW_USER_COMPLETION_STATS`,
  ranked by `total_points DESC`, SHALL be shown (not restricted to admins)

### Requirement: Categories CRUD without package indirection
`category_save` and `category_delete` SHALL perform plain `INSERT`/`UPDATE`/
`DELETE` statements directly against `CATEGORIES`, with no PL/SQL package
indirection — the one deliberate exception to the pattern of routing todo
DML through `TODO_PKG`/`TODO_UI_PKG`.

#### Scenario: Category save is a direct DML statement
- **WHEN** an admin submits the category form
- **THEN** `category_save` SHALL issue a direct `INSERT` (new category) or
  `UPDATE` (existing category) against `CATEGORIES`, with no intervening
  package call
