## ADDED Requirements

### Requirement: Points are awarded on todo completion
The system SHALL award a user points when one of their todos is completed,
equal to the todo's priority multiplied by the `POINTS_PER_PRIORITY` setting
(default 10), plus a streak bonus.

#### Scenario: Points awarded proportional to priority
- **WHEN** a user completes a todo with priority 4 and
  `POINTS_PER_PRIORITY` is 10
- **THEN** the user's total_points increases by at least 40 (plus any
  streak bonus)

### Requirement: Consecutive-day streaks accrue a bonus
The system SHALL track each user's current daily completion streak in
`users.current_streak` and `users.last_done_date`. Completing a todo on the
day after the user's last completion SHALL increment the streak; completing
on the same day SHALL keep the streak unchanged; completing after a gap of
more than one day SHALL reset the streak to 1. The bonus awarded SHALL equal
`(new_streak - 1) * STREAK_BONUS` (default STREAK_BONUS is 5).

#### Scenario: Streak continues on the next consecutive day
- **WHEN** a user's last_done_date is yesterday and they complete a todo
  today
- **THEN** current_streak increases by 1 and a streak bonus of
  `(new_streak - 1) * STREAK_BONUS` is added to total_points

#### Scenario: Multiple completions in the same day do not increase streak
- **WHEN** a user completes a second todo on the same calendar day as their
  last completion
- **THEN** current_streak remains the same as before this completion

#### Scenario: Streak resets after a gap
- **WHEN** a user's last_done_date is more than one day in the past and they
  complete a todo today
- **THEN** current_streak resets to 1

#### Scenario: First-ever completion starts a streak of 1
- **WHEN** a user with a null last_done_date completes their first todo
- **THEN** current_streak is set to 1
