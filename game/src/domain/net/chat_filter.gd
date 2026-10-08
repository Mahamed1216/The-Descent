class_name ChatFilter
extends RefCounted
## Hides words in what players say (decision 0057), letter for letter, as stars.
##
## Two lists: words hidden wherever they appear inside a word, and words innocent inside longer
## ones (hell in hello), hidden only standing whole or with a common ending. Every instance server
## hides the slurs no username may hold before a line goes anywhere; a player's own machine may
## hide milder words as well, if they choose.
##
## A word is read leniently, since people write round filters:
## - case is ignored, and digits, signs and letters of other alphabets drawn like ours read as the
##   letters they stand for;
## - marks inside a word are skipped, so "s.l.u.r" is read as one word;
## - a run of single letters with spaces between is read as the word it spells.
##
## A word written in digits alone is a number, and is never hidden.

## Endings a whole word is still hidden with.
const ENDINGS: Array[String] = ["", "s", "es", "ed", "er", "ing", "y"]
const MASK: String = "*"
## What each of these is read as, letter for letter: digits, signs, Cyrillic and Greek letters
## drawn like ours, and accented letters.
const LOOK_ALIKES: String = "01345789@$аеорсухіјѕԁкмтвнαορικντυàáâãäåèéêëìíîïòóôõöùúûüçñýÿ"
const READ_AS: String = "oieastbgasaeopcyxijsdkmtbhaopikvtuaaaaaaeeeeiiiiooooouuuucnyy"
## What stands in for letters without being one: a word of these alone is never hidden.
const DIGITS_AND_SIGNS: String = "0123456789@$"

var _anywhere: PackedStringArray = PackedStringArray()
var _whole: PackedStringArray = PackedStringArray()


func _init(anywhere: Array = [], whole: Array = []) -> void:
	for word: Variant in anywhere:
		var read: String = read_as_letters(str(word))
		if not read.is_empty():
			_anywhere.append(read)
	for word: Variant in whole:
		var read: String = read_as_letters(str(word))
		if not read.is_empty():
			_whole.append(read)


## Whether it hides nothing at all.
func is_empty() -> bool:
	return _anywhere.is_empty() and _whole.is_empty()


## [param text] with every word it hides written as stars, letter for letter, and the rest as it
## was.
func clean(text: String) -> String:
	if is_empty() or text.is_empty():
		return text
	var hidden: PackedByteArray = PackedByteArray()
	hidden.resize(text.length())
	for word: Array in _words_of(text):
		_hide(word[0], word[1], hidden)
	var letters: PackedStringArray = PackedStringArray()
	for index in text.length():
		letters.append(MASK if hidden[index] == 1 else text[index])
	return "".join(letters)


## [param word] as this filter reads it: lower case, look-alikes read as the letters they stand
## for, and marks left out.
static func read_as_letters(word: String) -> String:
	var read: String = ""
	for index in word.length():
		read += _letter_of(word[index])
	return read


## What [param letter] is read as: a letter, or nothing for a mark.
static func _letter_of(letter: String) -> String:
	var lower: String = letter.to_lower()
	var at: int = LOOK_ALIKES.find(lower)
	if at != -1:
		return READ_AS[at]
	if lower == "_" or not lower.is_valid_unicode_identifier():
		return ""
	return lower


## The words of [param text] as they are read, each with where its letters stand in [param text],
## and every run of single letters joined into the word it spells.
static func _words_of(text: String) -> Array:
	var words: Array = []
	var read: String = ""
	var at: PackedInt32Array = PackedInt32Array()
	var lettered: bool = false
	for index in text.length() + 1:
		var letter: String = text[index] if index < text.length() else " "
		if letter.strip_edges().is_empty():
			# A word of digits alone is a number, never a word to hide.
			if lettered:
				words.append([read, at])
			read = ""
			at = PackedInt32Array()
			lettered = false
			continue
		var as_letter: String = _letter_of(letter)
		if as_letter.is_empty():
			continue
		if not DIGITS_AND_SIGNS.contains(letter):
			lettered = true
		read += as_letter
		at.append(index)
	return _joined(words)


## [param words] with each run of two or more single letters made one word.
static func _joined(words: Array) -> Array:
	var joined: Array = []
	var run: Array = []
	for word: Array in words + [["", PackedInt32Array()]]:
		var read: String = word[0]
		if read.length() == 1:
			run.append(word)
			continue
		if run.size() == 1:
			joined.append(run[0])
		elif run.size() > 1:
			var spelt: String = ""
			var at: PackedInt32Array = PackedInt32Array()
			for letter: Array in run:
				spelt += letter[0]
				at.append_array(letter[1])
			joined.append([spelt, at])
		run = []
		if not read.is_empty():
			joined.append(word)
	return joined


## Marks in [param hidden] every letter of [param read], standing [param at] in the text, that
## belongs to a word this filter hides.
func _hide(read: String, at: PackedInt32Array, hidden: PackedByteArray) -> void:
	for word in _anywhere:
		var from: int = read.find(word)
		while from != -1:
			for offset in word.length():
				hidden[at[from + offset]] = 1
			from = read.find(word, from + 1)
	for word in _whole:
		for ending in ENDINGS:
			if read == word + ending:
				for index in at:
					hidden[index] = 1
				return
