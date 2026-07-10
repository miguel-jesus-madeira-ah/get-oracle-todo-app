## ADDED Requirements

### Requirement: Session-Based Login
The web UI SHALL authenticate users via a login form and maintain a
server-side session referenced by a browser cookie.

#### Scenario: Successful login creates a session
- **WHEN** valid credentials are submitted to `do-login`
- **THEN** a session row is created in `todo_web_sessions` with a random
  token, the user's id/username/admin flag, and an 8-hour expiry, and the
  browser is given a `TODO_SESS` cookie set to that token before being
  redirected to the dashboard

#### Scenario: Failed login redisplays the form
- **WHEN** invalid credentials are submitted to `do-login`
- **THEN** the login page is re-rendered with an "Invalid username or
  password." error and no session is created

#### Scenario: Logout ends the session
- **WHEN** an authenticated user visits `logout`
- **THEN** their session row is deleted, the session cookie is expired, and
  they are redirected to the login page

#### Scenario: Session expiry
- **WHEN** a request's `TODO_SESS` cookie references a session whose
  `expires_at` has passed (or does not exist)
- **THEN** the request is treated as unauthenticated

### Requirement: Authentication Gate on Protected Pages
Every page other than login SHALL require a valid session and redirect
unauthenticated visitors to the login page.

#### Scenario: Unauthenticated access to dashboard/todos/forms
- **WHEN** a request without a valid session hits `home`, `list_todos`,
  `todo_form`, `save`, `complete`, `cancel`, or `subtasks`
- **THEN** the user is redirected to `login`

### Requirement: Admin-Only Navigation
The web UI SHALL only expose category management and the audit log to
admin users.

#### Scenario: Admin sees extra navigation
- **WHEN** an authenticated user with `is_admin = 'Y'` views any page
- **THEN** the navigation bar includes links to "Categories" and "Audit Log"

#### Scenario: Non-admin does not see extra navigation
- **WHEN** an authenticated user with `is_admin = 'N'` views any page
- **THEN** the navigation bar does not include "Categories" or "Audit Log"

### Requirement: Dashboard Summary
The web UI SHALL show the current user's open, overdue, and done todo counts
plus a team leaderboard ranked by points.

#### Scenario: Viewing the dashboard
- **WHEN** an authenticated user visits `home`
- **THEN** the page shows their open/overdue/done counts from
  `vw_todo_dashboard` and a leaderboard table from
  `vw_user_completion_stats` ranked by `total_points` descending

### Requirement: Todo List Filtering
The web UI SHALL allow filtering the active-todos list by status, category,
priority, and overdue-only.

#### Scenario: Filtering by criteria
- **WHEN** `list_todos` is called with any combination of `p_status`,
  `p_category`, `p_priority`, `p_overdue`
- **THEN** only todos from `vw_active_todos` matching all supplied filters
  are shown, ordered by priority descending then due date then id

### Requirement: Todo Form Create/Edit
The web UI SHALL provide a single form for creating and editing todos,
enforcing the same business rules as the underlying package procedures.

#### Scenario: Creating blocked by active-todo limit
- **WHEN** a user submits a new todo while already at their active-todo
  limit
- **THEN** the form is redisplayed with an error message stating the current
  count and limit, and no todo is created

#### Scenario: Editing blocked by open children when marking DONE
- **WHEN** a user submits an edit setting status to `DONE` for a todo that
  has unfinished (non-`DONE`) children
- **THEN** the form is redisplayed with an error that the todo has
  unfinished subtasks, and the update is not applied

#### Scenario: Unexpected error surfaces on the form
- **WHEN** saving a todo raises any other database error
- **THEN** the form is redisplayed showing the raw `SQLERRM` as the error
  message

### Requirement: Complete and Cancel Actions
The web UI SHALL expose one-click complete and cancel actions from the todo
list, delegating to the underlying package logic and surfacing errors as
flash messages rather than failing the page.

#### Scenario: Completing from the list
- **WHEN** the "Done" action is submitted for a todo id
- **THEN** `TODO_PKG.complete_todo` is invoked and the user is redirected to
  the list with a success or error message depending on the outcome

#### Scenario: Cancelling from the list
- **WHEN** the "Cancel" action is submitted for a todo id
- **THEN** `TODO_PKG.cancel_todo` is invoked and the user is redirected to
  the list with a message noting the todo and its open subtasks were
  cancelled, or an error message on failure

### Requirement: Category Management Pages
The web UI SHALL provide pages to list, save, and delete categories,
intended for admin use.

#### Scenario: Listing categories
- **WHEN** `category_list` is requested
- **THEN** all categories are shown

#### Scenario: Saving a category
- **WHEN** `category_save` is submitted with a name (and optional id and
  description)
- **THEN** the category is created or updated accordingly

#### Scenario: Deleting a category
- **WHEN** `category_delete` is submitted with a category id
- **THEN** the category is removed if not referenced by any todos

### Requirement: Audit Log Page
The web UI SHALL provide a page displaying the `todo_audit` history.

#### Scenario: Viewing the audit log
- **WHEN** an authenticated (admin) user visits `audit`
- **THEN** audit entries from `todo_audit` are displayed
