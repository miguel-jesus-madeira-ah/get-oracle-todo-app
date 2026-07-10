## ADDED Requirements

### Requirement: Categories have a unique name
The system SHALL store categories with a unique, non-null name and an
optional description. The `categories` table SHALL enforce name uniqueness
via `uq_categories_name`.

#### Scenario: Duplicate category name rejected
- **WHEN** a category is created with a name that already exists
- **THEN** the database unique constraint rejects the insert

#### Scenario: Category created successfully
- **WHEN** an admin submits a new, unique category name (with optional
  description) via the category management form
- **THEN** a new row is inserted into `categories` and the category appears
  in the category list

### Requirement: Category management is restricted to admins
The system SHALL only allow users with the admin role to view, create,
update, or delete categories through the web UI.

#### Scenario: Non-admin is denied access to category management
- **WHEN** a logged-in user without the admin role requests the category
  list, save, or delete page
- **THEN** the system displays an access-denied message and performs no
  category changes

#### Scenario: Admin updates a category
- **WHEN** an admin submits an update to an existing category's name or
  description
- **THEN** the corresponding row in `categories` is updated

### Requirement: Categories in use cannot be silently orphaned
The system SHALL attempt to delete a category on admin request; if the
category is still referenced by existing todos, the delete SHALL fail and
report an error rather than leaving todos with a dangling reference.

#### Scenario: Delete an unused category
- **WHEN** an admin deletes a category with no todos referencing it
- **THEN** the category row is removed

#### Scenario: Delete a category still referenced by todos
- **WHEN** an admin attempts to delete a category referenced by one or more
  todos
- **THEN** the database foreign key constraint prevents the delete and the
  system reports the error to the admin
