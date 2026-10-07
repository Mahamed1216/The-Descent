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
	delta: float
) -> Result:
	var steering: Vector2 = clean_steering(steer)
	var result: Result = Result.new()
	result.sprinting = sprint and steering != Vector2.ZERO and not stamina.is_exhausted()
	if result.sprinting:
		# Draining may empty the pool, which is how sprinting runs a delver into exhaustion.
		stamina.drain(stamina_profile.sprint_cost_per_second * delta)
	result.velocity = MovementSolver.solve(
		velocity, steering, movement, result.sprinting, 0.0, delta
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
