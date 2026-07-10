## ADDED Requirements

### Requirement: Password Hashing
The system SHALL store only a salted/derived hash of a user's password, never
the plaintext password.

#### Scenario: Hash computation
- **WHEN** a password is set for a username
- **THEN** the stored `password_hash` is
  `RAWTOHEX(STANDARD_HASH(UPPER(username) || ':' || password, 'SHA256'))`,
  binding the hash to that specific username

### Requirement: Credential Authentication
The system SHALL authenticate a username/password pair only against active
users with a matching password hash.

#### Scenario: Valid credentials
- **WHEN** `authenticate` is called with a username (case-insensitive) and
  password whose computed hash matches the stored `password_hash`, and the
  user's `is_active` flag is `Y`
- **THEN** authentication succeeds (returns TRUE)

#### Scenario: Invalid password
- **WHEN** the computed hash does not match the stored hash
- **THEN** authentication fails (returns FALSE)

#### Scenario: Unknown or inactive user
- **WHEN** the username does not exist, or exists but `is_active` is `N`
- **THEN** authentication fails (returns FALSE)

### Requirement: Admin Role
The system SHALL support an `is_admin` flag per user, defaulting to `N`,
constrained to values `Y` or `N`.

#### Scenario: Checking admin status
- **WHEN** `is_admin` is queried for an existing username
- **THEN** it returns TRUE if the user's `is_admin` column is `Y`, otherwise
  FALSE (including for unknown usernames)

### Requirement: Resolving User Identity
The system SHALL be able to resolve a username (case-insensitively) to its
internal user id.

#### Scenario: Known username
- **WHEN** `current_user_id` is called with an existing username
- **THEN** the corresponding user id is returned

#### Scenario: Unknown username
- **WHEN** `current_user_id` is called with a username that does not exist
- **THEN** NULL is returned
