extends GdUnitTestSuite
## The contract board as the game shows it (decision 0037): reading the server's board, and
## the panel forwarding a click on a finished contract and nothing else. The server decides
## every contract; these only check the game shows and asks faithfully.


func _row(overrides: Dictionary = {}) -> Dictionary:
	var row: Dictionary = {
		"id": "two_rattlers",
		"title": "Two Rattlers",
		"text": "Two skeleton rattlers.",
		"cadence": "daily",
		"tier": "routine",
		"period": "2026-10-04",
		"target": 2,
		"progress": 1,
		"completed": false,
		"collected": false,
		"reward": {"gold": 50},
	}
	row.merge(overrides, true)
	return row


func test_reads_a_routine_contract() -> void:
	var entry: ContractEntry = ContractEntry.from_dictionary(_row())
	assert_str(entry.id).is_equal("two_rattlers")
	assert_bool(entry.hard).is_false()
	assert_str(entry.progress_text()).is_equal("1/2")
	assert_str(entry.reward_text()).is_equal("50 gold")
	assert_bool(entry.is_collectable()).is_false()


func test_reads_a_hard_contract_paying_coin() -> void:
	var entry: ContractEntry = ContractEntry.from_dictionary(
		_row({"tier": "hard", "reward": {"token": "15"}, "progress": 2, "completed": true})
	)
	assert_bool(entry.hard).is_true()
	assert_int(entry.reward_coin).is_equal(15)
	assert_str(entry.reward_text()).is_equal("15 coin")
	assert_str(entry.progress_text()).is_equal("collect")
	assert_bool(entry.is_collectable()).is_true()


func test_a_paid_contract_cannot_be_collected_again() -> void:
	var entry: ContractEntry = ContractEntry.from_dictionary(
		_row({"progress": 2, "completed": true, "collected": true})
	)
	assert_str(entry.progress_text()).is_equal("paid")
	assert_bool(entry.is_collectable()).is_false()


func test_never_shows_more_progress_than_the_target() -> void:
	var entry: ContractEntry = ContractEntry.from_dictionary(_row({"progress": 99}))
	assert_int(entry.progress).is_equal(2)


func test_says_how_long_until_a_board_turns_over() -> void:
	var now: float = Time.get_unix_time_from_datetime_string("2026-10-04T15:00:00")
	assert_str(ContractEntry.time_until("2026-10-05T00:00:00.000Z", now)).is_equal("9h")
	assert_str(ContractEntry.time_until("2026-10-12T00:00:00.000Z", now)).is_equal("7d 9h")
	assert_str(ContractEntry.time_until("2026-10-04T15:30:00.000Z", now)).is_equal("30m")
	assert_str(ContractEntry.time_until("2026-10-04T14:00:00.000Z", now)).is_equal("now")
	assert_str(ContractEntry.time_until("", now)).is_equal("")


func test_the_panel_forwards_only_a_finished_unpaid_contract() -> void:
	var board: ContractBoard = auto_free(ContractBoard.new())
	board.size = Vector2(890.0, 100.0)
	(
		board
		. show_board(
			{
				"daily":
				{
					"contracts":
					[
						_row(),
						_row({"id": "done", "progress": 2, "completed": true}),
						_row({"id": "paid", "progress": 2, "completed": true, "collected": true}),
					]
				},
				"weekly": {"contracts": []},
			},
			0.0
		)
	)
	var asked: Array[String] = []
	board.collect_requested.connect(func(entry: ContractEntry) -> void: asked.append(entry.id))
	for index in 3:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = board.row_rect(0, index).get_center()
		board._gui_input(click)
	assert_array(asked).is_equal(["done"])


func test_offline_the_board_shows_a_note_and_no_contracts() -> void:
	var board: ContractBoard = auto_free(ContractBoard.new())
	board.size = Vector2(890.0, 100.0)
	board.show_note("offline")
	assert_object(board.entry_at(board.row_rect(0, 0).get_center())).is_null()
