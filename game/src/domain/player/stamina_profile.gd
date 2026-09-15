class_name StaminaProfile
extends Resource
## Data driven stamina tuning.
##
## Separate from [MovementProfile] because armour and organs change these
## independently: a Leviathan Lung should be able to change stamina without
## touching walking speed.

## Maximum stamina.
@export_range(1.0, 1000.0, 1.0) var capacity: float = 100.0

## Stamina restored per second once regeneration has resumed.
@export_range(0.0, 200.0, 0.5) var regen_per_second: float = 18.0

## Quiet period after the last expenditure before regeneration resumes.
## This is what makes stamina a resource to plan around rather than a cooldown.
@export_range(0.0, 10.0, 0.05) var regen_delay: float = 0.75

## Fraction of capacity that must be recovered before an exhausted actor may
## spend again. Hitting zero has a real consequence.
@export_range(0.0, 1.0, 0.01) var recovery_ratio: float = 0.25

## Stamina drained per second while sprinting.
@export_range(0.0, 200.0, 0.5) var sprint_cost_per_second: float = 16.0

## Stamina taken by one dodge, charged up front.
@export_range(0.0, 500.0, 0.5) var dodge_cost: float = 22.0
