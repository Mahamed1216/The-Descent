extends GdUnitTestSuite
## Amounts and times as the vault page shows them (decision 0051): base units, as the server
## sends every amount, become whole tokens without ever passing through a number too big to hold.


func test_whole_tokens_are_the_digits_before_the_point() -> void:
	assert_int(VaultMoney.whole("50000000000000000000000", 18)).is_equal(50_000)
	assert_int(VaultMoney.whole("100000000000000000000000000", 18)).is_equal(100_000_000)
	assert_int(VaultMoney.whole("999", 18)).is_equal(0)
	assert_int(VaultMoney.whole("0", 18)).is_equal(0)


func test_an_amount_reads_with_its_thousands_and_up_to_two_decimals() -> void:
	assert_str(VaultMoney.text("48500000000000000000000", 18)).is_equal("48,500")
	assert_str(VaultMoney.text("1500000000000000000", 18)).is_equal("1.5")
	assert_str(VaultMoney.text("1234560000000000000000", 18)).is_equal("1,234.56")
	assert_str(VaultMoney.text("1000000000000000001", 18)).is_equal("1")
	assert_str(VaultMoney.text("50000000000000000", 18)).is_equal("0.05")
	assert_str(VaultMoney.text("0", 18)).is_equal("0")


func test_thousands_are_marked() -> void:
	assert_str(VaultMoney.grouped(0)).is_equal("0")
	assert_str(VaultMoney.grouped(999)).is_equal("999")
	assert_str(VaultMoney.grouped(1000)).is_equal("1,000")
	assert_str(VaultMoney.grouped(1_234_567)).is_equal("1,234,567")


func test_a_time_reads_as_its_date_and_minute() -> void:
	assert_str(VaultMoney.when("2026-10-07T14:08:31.018Z")).is_equal("2026-10-07 14:08")
	assert_str(VaultMoney.when("soon")).is_equal("soon")


func test_anything_but_digits_reads_as_nothing() -> void:
	assert_str(VaultMoney.digits_of("12a")).is_equal("0")
	assert_str(VaultMoney.digits_of(null)).is_equal("0")
	assert_str(VaultMoney.digits_of("-5")).is_equal("0")
	assert_str(VaultMoney.digits_of(" 42 ")).is_equal("42")
