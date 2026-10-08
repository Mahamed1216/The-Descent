extends GdUnitTestSuite
## Whether a killing was unprovoked, and whether it was a betrayal (decision 0056): the owner's
## rules, tested as the plan lists them.


func test_an_unprovoked_kill_is_one_with_no_blow_from_the_victim_in_the_last_minute() -> void:
	var judge: KillJudge = KillJudge.new()
	assert_bool(judge.unprovoked("killer", "victim", false, 100.0)).is_true()
	# Struck by the victim moments ago: self-defence.
	judge.struck("killer", "victim", 90.0)
	assert_bool(judge.unprovoked("killer", "victim", false, 100.0)).is_false()
	# A minute and more since: unprovoked again.
	assert_bool(judge.unprovoked("killer", "victim", false, 151.0)).is_true()


func test_killing_a_skulled_player_earns_nothing() -> void:
	var judge: KillJudge = KillJudge.new()
	assert_bool(judge.unprovoked("killer", "victim", true, 100.0)).is_false()


func test_only_the_victims_blows_on_the_killer_provoke() -> void:
	var judge: KillJudge = KillJudge.new()
	# The killer struck first; the victim never struck back.
	judge.struck("victim", "killer", 95.0)
	assert_bool(judge.unprovoked("killer", "victim", false, 100.0)).is_true()
	# A third player's blows on the killer provoke nothing between these two.
	judge.struck("killer", "bystander", 99.0)
	assert_bool(judge.unprovoked("killer", "victim", false, 100.0)).is_true()


func test_killing_your_own_party_is_betrayal() -> void:
	var judge: KillJudge = KillJudge.new()
	assert_bool(judge.betrayal("killer", "victim", "party", "party", 100.0)).is_true()
	assert_bool(judge.betrayal("killer", "victim", "ours", "theirs", 100.0)).is_false()


func test_leaving_first_does_not_dodge_it_for_a_minute() -> void:
	var judge: KillJudge = KillJudge.new()
	judge.left("killer", "party", 80.0)
	assert_bool(judge.betrayal("killer", "victim", "killer#1", "party", 100.0)).is_true()
	assert_bool(judge.betrayal("killer", "victim", "killer#1", "party", 141.0)).is_false()
	# The victim having left the killer's party is no betrayal by the killer.
	var other: KillJudge = KillJudge.new()
	other.left("victim", "party", 95.0)
	assert_bool(other.betrayal("killer", "victim", "party-b", "victim#1", 100.0)).is_false()
