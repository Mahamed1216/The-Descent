class_name VaultMoney
extends RefCounted
## Amounts and times as the vault page shows them (decision 0051).
##
## The server sends every amount as a decimal string of base units, never a number: 50,000 tokens
## with 18 decimals is past what a 64-bit integer holds. Here a string of base units becomes
## whole tokens by cutting off its decimals, and whole tokens always fit, since the supply is
## capped at a billion.


## The whole tokens in [param base_units], a decimal string of base units with [param places]
## decimals: the part before the point.
static func whole(base_units: String, places: int) -> int:
	var digits: String = digits_of(base_units)
	if digits.length() <= places:
		return 0
	return digits.substr(0, digits.length() - places).to_int()


## [param base_units] as a player reads it: whole tokens with thousands marked, and up to two
## decimals when there is a fraction.
static func text(base_units: String, places: int) -> String:
	var digits: String = digits_of(base_units)
	var shown: String = grouped(whole(digits, places))
	if places == 0:
		return shown
	var fraction: String = digits.lpad(places + 1, "0").right(places).substr(0, 2).rstrip("0")
	return shown if fraction.is_empty() else "%s.%s" % [shown, fraction]


## [param value] with its thousands marked: 48500 as 48,500.
static func grouped(value: int) -> String:
	var digits: String = str(absi(value))
	var out: String = ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out


## An ISO time from the server as a player reads it: the date and the minute, in UTC.
static func when(iso: String) -> String:
	if iso.length() < 16:
		return iso
	return "%s %s" % [iso.substr(0, 10), iso.substr(11, 5)]


## [param value] if it is a decimal string of digits, or "0": the server's amounts, read safely.
static func digits_of(value: Variant) -> String:
	var shown: String = str(value).strip_edges()
	if shown.is_empty() or RegEx.create_from_string("^[0-9]+$").search(shown) == null:
		return "0"
	return shown
