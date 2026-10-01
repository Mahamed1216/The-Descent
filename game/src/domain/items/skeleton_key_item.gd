class_name SkeletonKeyItem
extends ItemDefinition
## A key that fits any lock once, and breaks in it.
##
## A floor's locked door has its own key somewhere on that floor, and finding it is
## the point of the lock. A skeleton key is the other way through: bought with gold
## before the run, carried in the pack, and spent on the first locked door the
## player tries without the right key. It is a way round a search, never a way to
## keep a door open, so it is gone once used.


func is_wearable() -> bool:
	return false
