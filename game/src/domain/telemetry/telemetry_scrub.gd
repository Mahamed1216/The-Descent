class_name TelemetryScrub
extends RefCounted
## What is taken out of anything the game sends about itself, on the player's own machine, before
## it is sent (decision 0063).
##
## A crash report carries the end of the game's log, and a log is written for whoever is fixing the
## game, not for strangers: it names folders under the player's own name, and could hold an address
## or a key-shaped string. Each is replaced with a word saying what was there. What is left says
## what the game was doing, and nothing about who was playing it.

## How much of a log a crash report carries, at most, in characters: its end.
const LOG_MOST: int = 16000

## What is replaced, in order, and with what. Folders under a person's name go first, so the name
## goes with the folder.
const PATTERNS: Array[Array] = [
	# A Windows user folder may have a space in it, as a name does: up to the next separator.
	["(?i)[a-z]:[\\\\/](users|documents and settings)[\\\\/][^\\\\/\\r\\n\"']+", "~"],
	["(?i)/(home|users)/[^/\\s\"']+", "~"],
	["[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<email>"],
	["0x[0-9a-fA-F]{40}", "<address>"],
	["\\b[0-9a-fA-F]{32,}\\b", "<hex>"],
	["[A-Za-z0-9_\\-]{40,}(\\.[A-Za-z0-9_\\-]{10,}){0,2}", "<token>"],
	["\\b(\\d{1,3}\\.){3}\\d{1,3}\\b", "<ip>"],
]

static var _compiled: Array[RegEx] = []


## [param text] with every folder under a person's name, email, address, key-shaped string and
## network address replaced.
static func scrub(text: String) -> String:
	if _compiled.is_empty():
		for pattern in PATTERNS:
			_compiled.append(RegEx.create_from_string(str(pattern[0])))
	var cleaned: String = text
	for index in PATTERNS.size():
		cleaned = _compiled[index].sub(cleaned, str(PATTERNS[index][1]), true)
	return cleaned


## The end of [param text], at most [param most] characters, starting at a line where it can.
static func tail(text: String, most: int = LOG_MOST) -> String:
	if text.length() <= most:
		return text
	var cut: String = text.right(most)
	var line: int = cut.find("\n")
	return cut.substr(line + 1) if line >= 0 and line < 400 else cut


## [param text] as plain printable text of at most [param most] characters, as the service takes
## an event's words: anything else becomes a question mark.
static func printable(text: String, most: int) -> String:
	var written: String = ""
	for letter in text.left(most):
		var code: int = letter.unicode_at(0)
		written += letter if code >= 0x20 and code <= 0x7e else "?"
	return written
