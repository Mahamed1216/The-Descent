class_name RunOutcome
extends RefCounted
## How a run ended.
##
## Three ways out, and they are not variations on one another. Extracting keeps
## everything, dying keeps almost nothing, and abandoning is what happens when a
## run is interrupted rather than finished — a crash, a quit, a power cut.
##
## Abandoning is treated as dying for the items at risk. A run that could be
## escaped by closing the window would make death optional, which would take the
## tension out of the only decision the game is built around.
##
## Returned as plain integers holding a [enum Kind] value. GDScript cannot use a
## class's own enum as a type annotation inside that same class.

enum Kind { EXTRACTED, DIED, ABANDONED }

## Names matching [enum Kind], for logs and test failures.
const NAMES: Array[String] = ["extracted", "died", "abandoned"]


## Readable name for [param outcome].
static func to_name(outcome: int) -> String:
	if outcome < 0 or outcome >= NAMES.size():
		return "unknown"
	return NAMES[outcome]


## Whether the player got out with what they were carrying.
static func kept_everything(outcome: int) -> bool:
	return outcome == Kind.EXTRACTED


## Whether the items at risk are forfeit, before protections are considered.
static func is_loss(outcome: int) -> bool:
	return outcome != Kind.EXTRACTED
