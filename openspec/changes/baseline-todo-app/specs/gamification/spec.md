## ADDED Requirements

### Requirement: Points Awarded on Completion
The system SHALL award a user points when they complete a todo, proportional
to the todo's priority.

#### Scenario: Points calculation
- **WHEN** a todo of priority P is completed
- **THEN** the user's `total_points` increases by
  `P * POINTS_PER_PRIORITY` (default 10 per priority level if the setting is
  absent)

### Requirement: Completion Streak Tracking
The system SHALL track each user's consecutive-day completion streak based
on the date of their most recent completion.

#### Scenario: First completion or gap of more than one day
- **WHEN** a user completes a todo and their `last_done_date` is NULL or
  more than one day before today
- **THEN** `current_streak` resets to 1

#### Scenario: Completion on the day after the last one
- **WHEN** a user completes a todo and their `last_done_date` is exactly
  one day before today
- **THEN** `current_streak` increments by 1

#### Scenario: Multiple completions on the same day
- **WHEN** a user completes more than one todo on the same calendar day
- **THEN** `current_streak` does not change further for subsequent
  completions that same day (stays at its current value)

### Requirement: Streak Bonus
The system SHALL award a bonus on top of base points, proportional to the
user's streak length at the time of completion.

#### Scenario: Bonus calculation
- **WHEN** a todo is completed and the user's new streak value is S
- **THEN** a bonus of `(S - 1) * STREAK_BONUS` points (default 5 per streak
  level if unset) is added to `total_points` in addition to the base
  priority-based points

### Requirement: Last Done Date Tracking
The system SHALL record the date of a user's most recent todo completion.

#### Scenario: Updating last_done_date
- **WHEN** a user completes a todo
- **THEN** `users.last_done_date` is set to today's date
