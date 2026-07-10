## ADDED Requirements

### Requirement: Unauthenticated requests are redirected to login
The system SHALL redirect any request to a protected page (dashboard, todo
list, todo form, subtasks, categories, audit log, save/complete/cancel
actions) to the login page when there is no valid session.

#### Scenario: Anonymous visit to dashboard redirects to login
- **WHEN** a request without a valid `TODO_SESS` session hits the home
  (dashboard) route
- **THEN** the system responds with a redirect (HTTP 302) to the login page

### Requirement: Dashboard shows personal stats and a leaderboard
The system SHALL render, for a logged-in user, counts of their open,
overdue, and done todos, and a leaderboard of all users ranked by
total_points showing points, streak, done count, active count, and
completion percentage.

#### Scenario: Dashboard displays the current user's counts
- **WHEN** a logged-in user requests the home page
- **THEN** the page shows their open_count, overdue_count, and done_count
  from `vw_todo_dashboard`

#### Scenario: Leaderboard ranks users by points
- **WHEN** the home page is rendered
- **THEN** it lists all users ordered by total_points descending with a
  rank number

### Requirement: Todo list supports filtering
The system SHALL allow filtering the active todo list by status, category,
priority, and an overdue-only flag, using `vw_active_todos` as the source of
active (OPEN/IN_PROGRESS) todos.

#### Scenario: Filter by status and category
- **WHEN** a user requests the todo list with status=OPEN and
  category=Work
- **THEN** only active Work-category todos with status OPEN are shown

#### Scenario: Overdue-only filter
- **WHEN** a user checks "overdue only" when listing todos
- **THEN** only todos whose due_date is in the past are shown

### Requirement: Todo form create/update enforces business rules from the UI
The system SHALL route new-todo submissions through the active-todo-limit
check before calling `TODO_PKG.add_todo`, and SHALL block marking an
existing todo DONE from the form if it has open children, surfacing the
error back on the form rather than a raw exception.

#### Scenario: Form blocks creation over the active limit
- **WHEN** a user submits the new-todo form while already at the
  active-todo limit
- **THEN** the form re-renders with an error message and no todo is created

#### Scenario: Form blocks marking DONE with open children
- **WHEN** a user submits the edit-todo form with status=DONE for a todo
  that has unfinished children
- **THEN** the form re-renders with an error message and the todo is not
  updated

### Requirement: Complete and cancel actions delegate to TODO_PKG
The system SHALL implement the "Done" and "Cancel" list actions by setting
the application user context (`TODO_PKG.set_current_user`) and then calling
`TODO_PKG.complete_todo` or `TODO_PKG.cancel_todo` respectively, surfacing
any raised error as a page message rather than failing the request.

#### Scenario: Completing from the list succeeds
- **WHEN** a user clicks "Done" on an eligible todo in the list
- **THEN** the todo is completed via `TODO_PKG.complete_todo` and the list
  page shows a success message

#### Scenario: Completing from the list surfaces business errors
- **WHEN** a user clicks "Done" on a todo that still has open subtasks
- **THEN** the list page shows the raised error message instead of
  completing the todo

### Requirement: Subtask hierarchy view
The system SHALL render the full descendant hierarchy of a todo, indented by
depth, using `fn_todo_descendants`, including each descendant's title,
status, priority, and owner.

#### Scenario: Viewing subtasks of a parent todo
- **WHEN** a user requests the subtasks page for a todo with nested
  children and grandchildren
- **THEN** the page lists all descendants with indentation proportional to
  their depth

### Requirement: Admin-only pages are gated by role
The system SHALL restrict the categories and audit log pages, and the
category save/delete actions, to users whose session has is_admin = 'Y'.

#### Scenario: Non-admin sees access-denied on categories page
- **WHEN** a logged-in non-admin requests the categories page
- **THEN** the page shows an access-denied message and no category data

#### Scenario: Admin navigation links are shown only to admins
- **WHEN** the page header is rendered for a logged-in user
- **THEN** the "Categories" and "Audit Log" navigation links are shown only
  if that user's session is_admin = 'Y'

### Requirement: Web UI routes are exposed via ORDS
The system SHALL expose all `TODO_WEB` procedures as ORDS REST templates
under the base path `/ords/todo/ui/`, mapping each route (login, do-login,
logout, home, todos, todo, save, complete, cancel, subtasks, categories,
category-save, category-delete, audit) to its corresponding procedure and
HTTP method (GET for views, POST for mutating actions).

#### Scenario: GET routes render pages
- **WHEN** an HTTP GET request is made to `/ords/todo/ui/todos`
- **THEN** ORDS invokes `TODO_WEB.list_todos` and returns the rendered HTML

#### Scenario: POST routes perform actions
- **WHEN** an HTTP POST request is made to `/ords/todo/ui/complete` with a
  todo id
- **THEN** ORDS invokes `TODO_WEB.complete` with that id
