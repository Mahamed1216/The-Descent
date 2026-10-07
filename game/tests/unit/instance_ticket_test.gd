extends GdUnitTestSuite
## Tickets into an instance (decision 0053): a ticket the secret signed lets its account into its
## own instance until it expires, and nothing else gets anyone in.

const NOW: int = 1_791_400_000
const INSTANCE: String = "inst-7f3a"

var _secret: PackedByteArray = "a secret long enough to sign with, at 32+".to_utf8_buffer()


func _fields(overrides: Dictionary = {}) -> Dictionary:
	var fields: Dictionary = {
		"account_id": "3f2a9c1e-0000-4000-8000-000000000000",
		"username": "Wanderer",
		"party_id": "party-1",
		"instance_id": INSTANCE,
		"issued_at": NOW - 10,
		"expires_at": NOW + 110,
	}
	fields.merge(overrides, true)
	return fields


func _refusal(text: String, secret: PackedByteArray = _secret) -> String:
	return InstanceTicket.check(text, secret, INSTANCE, NOW).refusal


func test_a_signed_ticket_lets_its_account_in() -> void:
	var checked: InstanceTicket.Checked = InstanceTicket.check(
		InstanceTicket.mint(_fields(), _secret), _secret, INSTANCE, NOW
	)
	assert_bool(checked.is_ok()).is_true()
	assert_str(checked.ticket.account_id).is_equal("3f2a9c1e-0000-4000-8000-000000000000")
	assert_str(checked.ticket.username).is_equal("Wanderer")
	assert_str(checked.ticket.party_id).is_equal("party-1")
	assert_int(checked.ticket.expires_at).is_equal(NOW + 110)


func test_a_ticket_for_another_instance_or_out_of_time_is_refused() -> void:
	(
		assert_str(_refusal(InstanceTicket.mint(_fields({"instance_id": "inst-other"}), _secret)))
		. is_equal(InstanceTicket.WRONG_INSTANCE)
	)
	(
		assert_str(
			_refusal(
				InstanceTicket.mint(_fields({"issued_at": NOW - 200, "expires_at": NOW}), _secret)
			)
		)
		. is_equal(InstanceTicket.EXPIRED)
	)
	(
		assert_str(
			_refusal(
				InstanceTicket.mint(
					_fields({"issued_at": NOW + 300, "expires_at": NOW + 400}), _secret
				)
			)
		)
		. is_equal(InstanceTicket.NOT_YET_VALID)
	)
	# However it was signed, no ticket lasts longer than the most a ticket may.
	(
		assert_str(_refusal(InstanceTicket.mint(_fields({"expires_at": NOW + 7 * 86400}), _secret)))
		. is_equal(InstanceTicket.TOO_LONG)
	)


func test_a_ticket_changed_after_signing_or_signed_by_another_secret_is_refused() -> void:
	var text: String = InstanceTicket.mint(_fields(), _secret)
	# Somebody else's name, under the same signature.
	var forged_body: String = (
		InstanceTicket
		. to_base64url(
			(
				JSON
				. stringify(
					{
						"v": 1,
						"acct": "someone-else",
						"name": "Admin",
						"party": "party-1",
						"inst": INSTANCE,
						"iat": NOW - 10,
						"exp": NOW + 110,
					}
				)
				. to_utf8_buffer()
			)
		)
	)
	assert_str(_refusal(forged_body + "." + text.get_slice(".", 1))).is_equal(
		InstanceTicket.BAD_SIGNATURE
	)
	var other: PackedByteArray = "another secret, just as long as the first".to_utf8_buffer()
	assert_str(_refusal(InstanceTicket.mint(_fields(), other))).is_equal(
		InstanceTicket.BAD_SIGNATURE
	)


func test_what_is_not_a_ticket_is_refused_without_complaint() -> void:
	for text: String in ["", "nodot", "a.b.c", "!!!.???", "e30.e30", "x".repeat(4000)]:
		assert_str(_refusal(text)).override_failure_message(text.left(20)).is_not_empty()
	# Signed, but not a payload a ticket has.
	var body: String = InstanceTicket.to_base64url("[1, 2, 3]".to_utf8_buffer())
	var signed: String = InstanceTicket.mint(_fields(), _secret)
	assert_str(_refusal(body + "." + signed.get_slice(".", 1))).is_equal(
		InstanceTicket.BAD_SIGNATURE
	)


func test_nothing_is_signed_or_checked_with_a_short_secret() -> void:
	var short: PackedByteArray = "too short".to_utf8_buffer()
	assert_str(InstanceTicket.mint(_fields(), short)).is_empty()
	assert_str(_refusal(InstanceTicket.mint(_fields(), _secret), short)).is_equal(
		InstanceTicket.NO_SECRET
	)


func test_base64url_reads_what_it_writes_with_or_without_padding() -> void:
	for text: String in ["", "a", "ab", "abc", "abcd", "ÿþ>?"]:
		var bytes: PackedByteArray = text.to_utf8_buffer()
		var written: String = InstanceTicket.to_base64url(bytes)
		(
			assert_bool(written.contains("=") or written.contains("+") or written.contains("/"))
			. is_false()
		)
		assert_array(Array(InstanceTicket.from_base64url(written))).is_equal(Array(bytes))
