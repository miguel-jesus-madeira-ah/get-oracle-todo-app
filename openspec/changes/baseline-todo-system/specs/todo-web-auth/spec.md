## ADDED Requirements

### Requirement: Password hashing
`TODO_UI_AUTH.hash_password` SHALL derive a stored credential as
`RAWTOHEX(STANDARD_HASH(UPPER(username) || ':' || password, 'SHA256'))`, an
intentionally weak/legacy scheme (no salt, no bcrypt, no work factor) kept as
a flag for the modernization exercise.

#### Scenario: Same password, different username produces a different hash
- **WHEN** two different usernames set the identical password
- **THEN** their stored `PASSWORD_HASH` values SHALL differ, because the
  username is mixed into the hash input

### Requirement: Credential storage
The system SHALL store each user's hashed password and admin flag in
`USERS.PASSWORD_HASH` and `USERS.IS_ADMIN` (added by
`07_auth_migration.sql`, guarded so re-running is a no-op if the columns
already exist). The system SHALL constrain `IS_ADMIN` to `'Y'`/`'N'` via the
check constraint `CK_USERS_ADMIN`.

#### Scenario: Migration is idempotent
- **WHEN** `07_auth_migration.sql` is run against a schema where
  `PASSWORD_HASH`/`IS_ADMIN` already exist
- **THEN** the column-add statements SHALL be skipped (checked via
  `USER_TAB_COLUMNS`) and no error SHALL occur

### Requirement: Authentication
`TODO_UI_AUTH.authenticate` SHALL return true only when a case-insensitive
username match exists, `IS_ACTIVE = 'Y'`, and the supplied password's hash
matches the stored `PASSWORD_HASH`; it SHALL return false (not raise) when no
matching active user exists.

#### Scenario: Correct credentials for an active user
- **WHEN** `authenticate` is called with a username/password pair matching an
  active user's stored hash
- **THEN** it SHALL return TRUE

#### Scenario: Wrong password
- **WHEN** `authenticate` is called with a valid username but an incorrect
  password
- **THEN** it SHALL return FALSE

#### Scenario: Inactive user cannot authenticate
- **WHEN** `authenticate` is called with valid credentials for a user whose
  `IS_ACTIVE = 'N'`
- **THEN** it SHALL return FALSE (the query filters on `IS_ACTIVE = 'Y'`)

#### Scenario: Unknown username
- **WHEN** `authenticate` is called with a username that does not exist
- **THEN** it SHALL return FALSE, catching `NO_DATA_FOUND` internally

### Requirement: Admin role lookup
`TODO_UI_AUTH.is_admin` SHALL return true only for users with
`IS_ADMIN = 'Y'`, and false for unknown usernames (catching
`NO_DATA_FOUND`).

#### Scenario: Seeded admins are recognized
- **WHEN** `is_admin` is called for `alice` or `carol`
- **THEN** it SHALL return TRUE (seeded as admins by
  `07_auth_migration.sql`)

#### Scenario: Seeded non-admins are recognized
- **WHEN** `is_admin` is called for `bob`, `dave`, or `erin`
- **THEN** it SHALL return FALSE

### Requirement: Session lifecycle
The web UI SHALL create a row in `TODO_WEB_SESSIONS` (token, user id,
username, admin flag, 8-hour expiry) on successful login, set a `TODO_SESS`
cookie holding the token, resolve the session on every subsequent page via
the private `ctx` function, and delete the row (plus expire the cookie) on
logout. Because ORDS pools database sessions, no session state may be kept
in PL/SQL package globals between requests — `TODO_WEB_SESSIONS` is the sole
source of truth.

#### Scenario: Successful login creates a session and redirects
- **WHEN** `TODO_WEB.do_login` is called with valid credentials
- **THEN** a new `TODO_WEB_SESSIONS` row SHALL be inserted with
  `expires_at = SYSTIMESTAMP + INTERVAL '8' HOUR`, a `TODO_SESS` cookie SHALL
  be set to the new token, and the request SHALL redirect to `home`

#### Scenario: Failed login re-renders the login page with an error
- **WHEN** `TODO_WEB.do_login` is called with invalid credentials
- **THEN** no session row SHALL be created and the login page SHALL be
  re-rendered with the message "Invalid username or password."

#### Scenario: Expired or missing token requires re-login
- **WHEN** any page-rendering procedure calls `ctx` and the `TODO_SESS`
  cookie is missing, or the matching `TODO_WEB_SESSIONS` row has
  `expires_at <= SYSTIMESTAMP`
- **THEN** `ctx` SHALL return an empty context (`user_id IS NULL`) and the
  calling page SHALL redirect to `login`

#### Scenario: Logout deletes the session
- **WHEN** `TODO_WEB.logout` is called with a valid session token
- **THEN** the corresponding `TODO_WEB_SESSIONS` row SHALL be deleted, the
  `TODO_SESS` cookie SHALL be expired, and the request SHALL redirect to
  `login`
