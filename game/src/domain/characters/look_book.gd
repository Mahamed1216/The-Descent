class_name LookBook
extends RefCounted
## The looks an account has saved, by name, to wear again on the next character. Decision 0072.
##
## Up to [constant CharacterLook.MOST_SAVED]. A look saved under a name already kept replaces it;
## a sixth name is refused rather than pushing an older look out unasked. Kept on the account, not
## the character, so a look outlives every delver that wore it.

var _saved: Array[Dictionary] = []


## The looks kept, in the order they were first saved: {"name", "look"} each.
func entries() -> Array[Dictionary]:
	return _saved.duplicate(true)


## How many are kept.
func size() -> int:
	return _saved.size()


## The look kept as [param name], or null.
func find(name: String) -> CharacterLook:
	for entry in _saved:
		if str(entry["name"]) == name:
			return CharacterLook.from_dictionary(entry["look"])
	return null


## The name of the look kept at [param index], counted round, or empty with none kept.
func name_at(index: int) -> String:
	return "" if _saved.is_empty() else str(_saved[posmod(index, _saved.size())]["name"])


## Keeps [param look] as [param name]: replacing a look of that name, or added when there is room.
## Whether it was kept.
func save(name: String, look: CharacterLook) -> bool:
	var named: String = LookBook.clean(name)
	if named.is_empty() or look == null:
		return false
	for entry in _saved:
		if str(entry["name"]) == named:
			entry["look"] = look.to_dictionary()
			return true
	if _saved.size() >= CharacterLook.MOST_SAVED:
		return false
	_saved.append({"name": named, "look": look.to_dictionary()})
	return true


## Forgets the look kept as [param name]. Whether there was one.
func forget(name: String) -> bool:
	for index in _saved.size():
		if str(_saved[index]["name"]) == name:
			_saved.remove_at(index)
			return true
	return false


## A name as kept: letters, numbers, hyphens and apostrophes in words a single space apart, no
## longer than a name may be. The server keeps no other (migration 0028).
static func clean(name: String) -> String:
	var kept: String = RegEx.create_from_string("[^A-Za-z0-9' -]").sub(name, "", true)
	var words: PackedStringArray = kept.split(" ", false)
	return " ".join(words).left(CharacterLook.LONGEST_NAME).strip_edges()


func to_array() -> Array:
	return _saved.duplicate(true)


## A book from what was saved or what the server sent: each entry with a name and a sound look,
## no more than may be kept, the rest left out.
static func from_array(data: Variant) -> LookBook:
	var book: LookBook = LookBook.new()
	if not data is Array:
		return book
	for entry: Variant in data:
		if not entry is Dictionary:
			continue
		var name: String = LookBook.clean(str((entry as Dictionary).get("name", "")))
		var look: Variant = (entry as Dictionary).get("look", {})
		if not name.is_empty() and CharacterLook.is_valid(look):
			book.save(name, CharacterLook.from_dictionary(look))
	return book
