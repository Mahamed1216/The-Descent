class_name DyeBook
extends Resource
## Every dye, and the rules for colouring gear with one. Decision 0040.
##
## The game's first cosmetics. A dye is bought for coin and applied to one piece of gear,
## whose picture and held model then wear its colour. It is purely visual, which is what keeps a
## coin sink from being a way to buy power. Washing a dye out is free; applying another costs
## that dye's price again.

const DEFAULT_PATH: String = "res://src/resources/cosmetics/dyes.tres"

static var _default: DyeBook = null

@export var dyes: Array[DyeDefinition] = []


## The book the game ships with.
static func load_default() -> DyeBook:
	if _default == null and ResourceLoader.exists(DEFAULT_PATH):
		_default = load(DEFAULT_PATH) as DyeBook
	return _default


## The dye called [param id], or null.
func find_dye(id: StringName) -> DyeDefinition:
	for dye in dyes:
		if dye != null and dye.id == id:
			return dye
	return null


## The colour [param item] is drawn in over its own: its dye's, or white for none.
static func tint_of(item: ItemInstance) -> Color:
	if item == null or item.dye == &"":
		return Color.WHITE
	var book: DyeBook = load_default()
	var dye: DyeDefinition = null if book == null else book.find_dye(item.dye)
	return Color.WHITE if dye == null else dye.colour


## Whether [param item] can be dyed: gear that is worn or held, not issued for a run, and not a
## character's first kit, which crumbles with it and would take the dye's price with it.
static func can_dye(item: ItemInstance) -> bool:
	return (
		item != null
		and item.definition != null
		and item.definition.is_wearable()
		and not item.definition is OrganItem
		and not item.issued
		and not item.is_kit()
	)


## Colours [param item] with [param dye], paying its price through [param economy]. The
## economy's answer; the item is only coloured when it is paid.
static func apply(
	item: ItemInstance, dye: DyeDefinition, economy: EconomyProvider, key: String
) -> EconomyResult:
	if economy == null:
		return EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0)
	if dye == null or not can_dye(item) or item.dye == dye.id:
		return EconomyResult.new(EconomyResult.Reason.INVALID_AMOUNT, economy.get_balance())
	var payment: EconomyResult = await economy.spend(dye.price, &"dye", key).settled()
	if payment.is_ok():
		item.dye = dye.id
	return payment


## Washes [param item] back to its own colours. Free.
static func wash(item: ItemInstance) -> bool:
	if item == null or item.dye == &"":
		return false
	item.dye = &""
	return true


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for dye in dyes:
		if dye == null:
			problems.append("null dye in the book")
			continue
		problems.append_array(dye.describe_problems())
		if seen.has(dye.id):
			problems.append("two dyes called %s" % dye.id)
		seen[dye.id] = true
	return problems
