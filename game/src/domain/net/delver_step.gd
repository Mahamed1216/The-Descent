class_name DelverStep
extends RefCounted
## One network tick of a delver's walking, online (decision 0053).
##
## The instance server runs this for every player, from the input that player sent, and decides
## where they are. The player's own machine runs exactly the same thing from the same input, to
## show them moving at once rather than a round trip later; when the server's answer arrives, the
## machine winds back to it and runs the ticks since again. That only works if both sides run
## the same rule, so the rule is here, apart from both, and is the offline delver's own: the same
## [MovementSolver], the same [StaminaPool], the same [Facing].
##
## The input is never trusted. Steering longer than one unit is cut to one, steering that is not
## a number is no steering, and sprinting needs stamina whatever the input says.
##
## What a delver carries and wears slows it as offline (decision 0055): [param load_ratio] and
## [param speed_multiplier] are what [LoadoutEffects] says, and what acting costs is scaled by
## [param cost_multiplier]. A swing or a guard holds a delver back by [param throttle], and rules
## out sprinting through [param may_sprint].


## How a delver goes this tick, besides where it steers: what it carries and wears, and what it is
## doing with its hands.
class Gait:
	extends RefCounted

	var load_ratio: float = 0.0
	var speed_multiplier: float = 1.0
	var cost_multiplier: float = 1.0
	## How much of its steering it moves by: less while swinging or behind a raised guard.
	var throttle: float = 1.0
	var may_sprint: bool = true


## Where a tick leaves a delver: the velocity to move by, and how they face.
class Result:
	extends RefCounted

	var velocity: Vector2 = Vector2.ZERO
	var facing: Facing.Direction = Facing.Direction.SOUTH
	var sprinting: bool = false


## Steps a delver moving at [param velocity], facing [param facing], with [param stamina], by
## [param delta] seconds of [param steer] and [param sprint]. [param stamina] is spent and
## regained in place.
static func step(
	velocity: Vector2,
	facing: Facing.Direction,
	stamina: StaminaPool,
	steer: Vector2,
	sprint: bool,
	movement: MovementProfile,
	stamina_profile: StaminaProfile,
	delta: float,
	gait: Gait = null
) -> Result:
	var how: Gait = gait if gait != null else Gait.new()
	var steering: Vector2 = clean_steering(steer)
	var result: Result = Result.new()
	result.sprinting = (
		sprint and how.may_sprint and steering != Vector2.ZERO and not stamina.is_exhausted()
	)
	if result.sprinting:
		# Draining may empty the pool, which is how sprinting runs a delver into exhaustion.
		stamina.drain(stamina_profile.sprint_cost_per_second * how.cost_multiplier * delta)
	result.velocity = MovementSolver.solve(
		velocity,
		steering * clampf(how.throttle, 0.0, 1.0),
		movement,
		result.sprinting,
		how.load_ratio,
		delta,
		how.speed_multiplier
	)
	stamina.tick(delta)
	# Facing follows steering rather than velocity, as offline.
	result.facing = (
		facing if steering == Vector2.ZERO else Facing.from_vector_stable(steering, facing)
	)
	return result


## [param steer] made safe to move by: no longer than one unit, and nothing at all for a value
## that is not a number.
static func clean_steering(steer: Vector2) -> Vector2:
	if not steer.is_finite():
		return Vector2.ZERO
	return MovementSolver.clamp_input(steer)
