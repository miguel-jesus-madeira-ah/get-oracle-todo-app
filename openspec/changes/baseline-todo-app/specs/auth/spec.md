## ADDED Requirements

### Requirement: Passwords are stored as salted-with-username SHA-256 hashes
The system SHALL never store plaintext passwords. `TODO_UI_AUTH.set_password`
SHALL compute and store a SHA-256 hash of the uppercased username
concatenated with the password, and `authenticate` SHALL compare against
this hash.

#### Scenario: Setting a password stores only a hash
- **WHEN** `set_password` is called for a user with a given plaintext
  password
- **THEN** `users.password_hash` is set to the hex-encoded SHA-256 hash of
  `UPPER(username) || ':' || password`, and the plaintext password is not
  stored anywhere

#### Scenario: Authentication succeeds with correct credentials
- **WHEN** `authenticate` is called with a username and password matching
  the stored hash for an active user
- **THEN** it returns TRUE

#### Scenario: Authentication fails with incorrect password
- **WHEN** `authenticate` is called with a password that does not match the
  stored hash
- **THEN** it returns FALSE

#### Scenario: Authentication fails for unknown or inactive user
- **WHEN** `authenticate` is called for a username that does not exist, or
  whose `is_active` flag is not 'Y'
- **THEN** it returns FALSE

### Requirement: Users have an admin role flag
The system SHALL store an `is_admin` flag ('Y'/'N') per user, defaulting to
'N', constrained by `ck_users_admin` to only 'Y' or 'N'. `is_admin` SHALL
determine access to admin-only web UI features (categories, audit log).

#### Scenario: Admin flag grants elevated access
- **WHEN** a user's is_admin flag is 'Y'
- **THEN** `TODO_UI_AUTH.is_admin` returns TRUE for that username and the
  web UI exposes admin-only navigation links and pages to them

#### Scenario: Non-admin flag restricts access
- **WHEN** a user's is_admin flag is 'N' or the user does not exist
- **THEN** `TODO_UI_AUTH.is_admin` returns FALSE

### Requirement: Web sessions are token-based with expiry
The system SHALL create a session record in `todo_web_sessions` on
successful login, containing a random token, the user's id, username, admin
flag, creation time, and an expiry 8 hours after creation. The system SHALL
treat a session as valid only while the current time is before its
expires_at.

#### Scenario: Successful login creates a session and cookie
- **WHEN** a user submits valid credentials to the login form
- **THEN** the system creates a `todo_web_sessions` row with a fresh token
  and an 8-hour expiry, and sets that token as the `TODO_SESS` cookie

#### Scenario: Expired session is treated as logged out
- **WHEN** a request presents a `TODO_SESS` token whose session row's
  expires_at is in the past
- **THEN** the system treats the request as unauthenticated

#### Scenario: Logout deletes the session and clears the cookie
- **WHEN** a logged-in user logs out
- **THEN** the system deletes the corresponding `todo_web_sessions` row and
  expires the `TODO_SESS` cookie
