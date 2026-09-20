extends GdUnitTestSuite
## The immutable local ledger: append only, gapless, idempotent, and adding up.
##
## The roadmap's Phase 8 asks for an immutable local ledger with transaction ids
## and tests for duplicate requests. These are those tests. What they are really
## guarding is one property: currency cannot move without being written down,
## and what was written down cannot change afterwards.


func _ledger() -> Ledger:
	return Ledger.new()


func test_a_new_ledger_is_empty_and_balances_at_nothing() -> void:
	var ledger: Ledger = _ledger()
	assert_bool(ledger.is_empty()).is_true()
	assert_int(ledger.size()).is_equal(0)
	assert_object(ledger.last()).is_null()
	assert_bool(ledger.audit(0)).is_true()


func test_entries_are_numbered_from_zero_with_no_holes() -> void:
	var ledger: Ledger = _ledger()
	for index in 5:
		ledger.append(LedgerEntry.Kind.CREDIT, 10, &"reward", "run:%d" % index, (index + 1) * 10)

	assert_int(ledger.size()).is_equal(5)
	assert_bool(ledger.is_gapless()).is_true()
	for index in 5:
		assert_int(ledger.entries()[index].sequence).is_equal(index)


func test_the_same_key_settles_once() -> void:
	# The duplicate request test the roadmap names. A double click, a retried
	# call and a replayed message are all the same shape, and all three have to
	# charge once.
	var ledger: Ledger = _ledger()
	assert_object(ledger.append(LedgerEntry.Kind.SPEND, 25, &"repair", "mend:7", 75)).is_not_null()

	var again: LedgerEntry = ledger.append(LedgerEntry.Kind.SPEND, 25, &"repair", "mend:7", 50)
	assert_object(again).is_null()
	assert_int(ledger.last_refusal()).is_equal(Ledger.Refusal.DUPLICATE_KEY)
	assert_int(ledger.size()).is_equal(1)


func test_a_duplicate_can_be_answered_with_what_happened_the_first_time() -> void:
	# Refusing is not enough. A caller that retries needs the original outcome,
	# or it cannot tell "already done" from "never happened".
	var ledger: Ledger = _ledger()
	var first: LedgerEntry = ledger.append(LedgerEntry.Kind.SPEND, 25, &"repair", "mend:7", 75)
	var found: LedgerEntry = ledger.find_by_key("mend:7")
	assert_object(found).is_same(first)
	assert_str(found.transaction_id).is_equal(first.transaction_id)


func test_an_empty_key_is_never_treated_as_a_duplicate() -> void:
	# Some movements genuinely cannot be repeated and pass no key. They must not
	# all collide with each other under the empty string.
	var ledger: Ledger = _ledger()
	assert_object(ledger.append(LedgerEntry.Kind.CREDIT, 5, &"found", "", 5)).is_not_null()
	assert_object(ledger.append(LedgerEntry.Kind.CREDIT, 5, &"found", "", 10)).is_not_null()
	assert_int(ledger.size()).is_equal(2)
	assert_bool(ledger.has_key("")).is_false()


func test_a_worthless_movement_is_refused_rather_than_recorded() -> void:
	var ledger: Ledger = _ledger()
	assert_object(ledger.append(LedgerEntry.Kind.SPEND, 0, &"nothing", "a", 0)).is_null()
	assert_int(ledger.last_refusal()).is_equal(Ledger.Refusal.INVALID_AMOUNT)
	assert_object(ledger.append(LedgerEntry.Kind.SPEND, -5, &"nothing", "b", 0)).is_null()
	assert_int(ledger.size()).is_equal(0)


func test_the_entries_add_up_to_the_balance() -> void:
	# The check the whole class exists for: a balance that does not match its
	# history is currency that moved without being recorded.
	var ledger: Ledger = _ledger()
	ledger.append(LedgerEntry.Kind.CREDIT, 100, &"extraction", "run:1", 100)
	ledger.append(LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 70)
	ledger.append(LedgerEntry.Kind.CREDIT, 5, &"extraction", "run:2", 75)

	assert_int(ledger.running_total()).is_equal(75)
	assert_bool(ledger.audit(75)).is_true()
	assert_bool(ledger.audit(74)).is_false()


func test_an_opening_balance_is_counted_before_the_first_entry() -> void:
	# What a save written before there was a ledger migrates into.
	var ledger: Ledger = _ledger()
	ledger.append(LedgerEntry.Kind.SPEND, 40, &"repair", "mend:1", 160)
	assert_bool(ledger.audit(160, 200)).is_true()
	assert_bool(ledger.audit(160)).is_false()


func test_a_spend_counts_against_the_balance_and_a_credit_for_it() -> void:
	var spend: LedgerEntry = LedgerEntry.new(0, LedgerEntry.Kind.SPEND, 12, &"repair", "a", 0)
	var credit: LedgerEntry = LedgerEntry.new(1, LedgerEntry.Kind.CREDIT, 12, &"reward", "b", 12)
	assert_int(spend.signed_amount()).is_equal(-12)
	assert_int(credit.signed_amount()).is_equal(12)


func test_a_transaction_id_is_unique_and_reproducible() -> void:
	# Reproducible so a saved entry's id can be recomputed and checked rather
	# than trusted, and unique so two movements are never one.
	assert_str(LedgerEntry.make_id(3, "mend:7")).is_equal(LedgerEntry.make_id(3, "mend:7"))
	assert_str(LedgerEntry.make_id(3, "mend:7")).is_not_equal(LedgerEntry.make_id(4, "mend:7"))
	assert_str(LedgerEntry.make_id(3, "mend:7")).is_not_equal(LedgerEntry.make_id(3, "mend:8"))


func test_a_ledger_survives_being_written_and_read_back() -> void:
	var ledger: Ledger = _ledger()
	ledger.append(LedgerEntry.Kind.CREDIT, 100, &"extraction", "run:1", 100)
	ledger.append(LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 70)

	var restored: Ledger = Ledger.from_array(ledger.to_array())
	assert_int(restored.size()).is_equal(2)
	assert_bool(restored.is_gapless()).is_true()
	assert_bool(restored.audit(70)).is_true()
	assert_str(restored.entries()[1].transaction_id).is_equal(ledger.entries()[1].transaction_id)


func test_a_key_spent_before_a_restart_is_still_spent_after_one() -> void:
	# The gap this replaced: idempotency used to be a dictionary held in memory,
	# so quitting the game cleared every key the session had.
	var ledger: Ledger = _ledger()
	ledger.append(LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 70)
	var restored: Ledger = Ledger.from_array(ledger.to_array())
	assert_bool(restored.has_key("mend:1")).is_true()
	assert_object(restored.append(LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 40)).is_null()


func test_a_hand_edited_history_is_dropped_rather_than_imported() -> void:
	# A save file is a text file on the player's disk. Importing a duplicated key
	# would let a spent key be spent again, and importing a renumbered entry
	# would break the gapless rule the audit depends on.
	var rows: Array = [
		LedgerEntry.new(0, LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 70).to_dictionary(),
		LedgerEntry.new(1, LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 40).to_dictionary(),
		LedgerEntry.new(9, LedgerEntry.Kind.SPEND, 30, &"repair", "mend:2", 10).to_dictionary(),
		"not an entry at all",
	]
	var ledger: Ledger = Ledger.from_array(rows)
	assert_int(ledger.size()).is_equal(1)
	assert_int(ledger.dropped_on_load()).is_equal(3)
	assert_bool(ledger.is_gapless()).is_true()


func test_a_transaction_id_edited_in_a_save_is_replaced_by_the_real_one() -> void:
	var row: Dictionary = (
		LedgerEntry.new(0, LedgerEntry.Kind.SPEND, 30, &"repair", "mend:1", 70).to_dictionary()
	)
	row["transaction_id"] = "tx-000000-deadbeef"
	var entry: LedgerEntry = LedgerEntry.from_dictionary(row)
	assert_str(entry.transaction_id).is_equal(LedgerEntry.make_id(0, "mend:1"))


func test_nothing_here_can_edit_an_entry_that_was_written() -> void:
	# Immutability is a property of the interface, not of good intentions: the
	# list handed out is a copy, so reaching into it changes nothing.
	var ledger: Ledger = _ledger()
	ledger.append(LedgerEntry.Kind.CREDIT, 100, &"extraction", "run:1", 100)
	var taken: Array[LedgerEntry] = ledger.entries()
	taken.clear()
	assert_int(ledger.size()).is_equal(1)
