extends Node
## Deposits and withdraws through the game's own vault code against a real server, indexer and
## signer (decision 0051), to prove the plan's acceptance for 10g end to end: a wallet signs in,
## deposits, sees the credit, withdraws and sees it arrive, with a link on chain at each step.
##
## The wallet's part is played outside the game, as a browser wallet would play it: signing the
## sign-in message for the CODE= this prints, sending the deposit to the vault it names, and
## signing the withdrawal for the WITHDRAW_CODE= it prints. It waits up to five minutes for each:
##   DESCENT_API_URL=http://127.0.0.1:8080 Godot --headless --path game \
##       res://tools/vault_smoke.tscn -- --tokens=500
## It never opens a browser, and as a tool it keeps its session apart from the player's.

const WAIT_SECONDS: float = 300.0
const STEP_SECONDS: float = 0.5

var _tokens: String = "500"


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--tokens="):
			_tokens = argument.trim_prefix("--tokens=")
	_run()


func _run() -> void:
	var failure: String = await _sign_in()
	var book: VaultBook = VaultBook.new()
	if failure.is_empty():
		failure = await _deposited(book)
	if failure.is_empty():
		failure = await _withdrawn(book)
	if not failure.is_empty():
		print("VAULT SMOKE FAIL: %s" % failure)
		get_tree().quit(1)
		return
	print("VAULT SMOKE PASS")
	get_tree().quit(0)


## Signs a wallet in as its own account, through the game's sign-in. What went wrong, or nothing.
func _sign_in() -> String:
	var sign_in: WalletSignIn = WalletSignIn.new()
	var answer: GameApi.Response = await GameApi.post("/v1/auth/wallet/start", {})
	if not sign_in.take_started(answer.status, answer.body, false):
		return "the server would not begin a sign-in: %s" % sign_in.words
	print("CODE=%s" % sign_in.user_code)
	var waited: float = 0.0
	while sign_in.stage == WalletSignIn.Stage.WAITING and waited < WAIT_SECONDS:
		await sign_in.tick(STEP_SECONDS)
		await get_tree().create_timer(STEP_SECONDS).timeout
		waited += STEP_SECONDS
	if sign_in.stage != WalletSignIn.Stage.CONFIRM:
		return "no wallet signed in: %s" % sign_in.words
	if not await sign_in.confirm():
		return "signing in was refused: %s" % sign_in.words
	print("SIGNED_IN account=%s wallet=%s" % [GameApi.account_id, sign_in.address])
	return ""


## Shows the vault, and waits for a deposit to be credited to it. What went wrong, or nothing.
func _deposited(book: VaultBook) -> String:
	await book.refresh()
	if book.vault.is_empty():
		return "the server named no vault"
	print("VAULT=%s balance=%s" % [book.vault, VaultMoney.text(book.balance, book.decimals)])
	var waited: float = 0.0
	while book.deposits.is_empty() and waited < WAIT_SECONDS:
		await get_tree().create_timer(2.0).timeout
		waited += 2.0
		await book.refresh()
	if book.deposits.is_empty():
		return "no deposit was credited"
	var deposit: Dictionary = book.deposits[0]
	print(
		(
			"CREDITED %s coin, balance %s, on chain %s"
			% [
				VaultMoney.text(str(deposit.get("amount", "0")), book.decimals),
				VaultMoney.text(book.balance, book.decimals),
				deposit.get("explorer_url"),
			]
		)
	)
	return ""


## Withdraws [member _tokens] in two clicks, and follows it until it arrives. What went wrong, or
## nothing.
func _withdrawn(book: VaultBook) -> String:
	var problem: String = book.withdraw_problem()
	if not problem.is_empty():
		return "a withdrawal could not begin: %s" % problem
	var flow: VaultFlow = VaultFlow.new(book)
	flow.begin()
	for digit in _tokens:
		flow.type_digit(digit)
	flow.review()
	if flow.stage != VaultFlow.Stage.CONFIRMING:
		return "the amount was refused: %s" % flow.words
	# The second click, as confirm() makes it, but without opening a browser.
	var answer: GameApi.Response = await GameApi.post(
		"/v1/wallet/withdrawals", {"tokens": flow.amount}, str(flow.get("_key"))
	)
	if not flow.take_asked(answer.status, answer.body):
		return "the server refused the withdrawal: %s" % flow.words
	print("WITHDRAW_CODE=%s id=%s" % [flow.user_code, flow.withdrawal_id])
	var waited: float = 0.0
	var last: String = ""
	while flow.stage != VaultFlow.Stage.DONE and waited < WAIT_SECONDS:
		if flow.stage == VaultFlow.Stage.FAILED:
			return "the withdrawal ended: %s" % flow.words
		await flow.tick(STEP_SECONDS)
		await get_tree().create_timer(STEP_SECONDS).timeout
		waited += STEP_SECONDS
		if flow.status != last:
			last = flow.status
			print("STATUS %s %s" % [last, flow.transaction_url])
	if flow.stage != VaultFlow.Stage.DONE:
		return "the withdrawal never arrived"
	await book.refresh()
	print(
		(
			"ARRIVED on chain %s; balance now %s, withdrawals listed %d"
			% [
				flow.transaction_url,
				VaultMoney.text(book.balance, book.decimals),
				book.withdrawals.size(),
			]
		)
	)
	return ""
