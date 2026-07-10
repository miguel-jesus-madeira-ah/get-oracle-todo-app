## ADDED Requirements

### Requirement: Category Creation and Uniqueness
The system SHALL allow creating categories with a unique name and optional
description, used to classify todos.

#### Scenario: Successful category creation
- **WHEN** a category is saved with a name not already in use
- **THEN** a new category row is created (or, if an id is supplied, the
  existing category is updated)

#### Scenario: Duplicate category name
- **WHEN** a category is saved with a name that already exists
- **THEN** the database unique constraint `uq_categories_name` rejects the
  operation

### Requirement: Category Listing
The system SHALL allow listing all categories, ordered by name.

#### Scenario: List categories
- **WHEN** the category list is requested
- **THEN** all categories are returned ordered alphabetically by name

### Requirement: Category Deletion
The system SHALL allow deleting a category. Todos referencing a deleted
category retain their `category_id` foreign key relationship rules as
enforced by the schema.

#### Scenario: Delete an unused category
- **WHEN** a category with no referencing todos is deleted
- **THEN** the category row is removed

#### Scenario: Delete a category referenced by todos
- **WHEN** a category still referenced by one or more todos is deleted
- **THEN** the operation fails due to the `fk_todos_category` foreign key
  constraint, unless the referencing todos' `category_id` is cleared first
