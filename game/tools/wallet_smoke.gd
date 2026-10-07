extends Node
## Signs wallets in through the game's own code against a real server (decision 0047), to prove
## the wiring end to end: it links a wallet to the device account the game signed in with, then
## signs a fresh wallet in as its own account and plays as it, and chooses that account's name
## (decision 0052).
##
## The page's part, a wallet signing, is played by the service's dev:wallet-sign, given each code
## this prints. It waits up to two minutes for each:
##   DESCENT_API_URL=http://127.0.0.1:8080 Godot --headless --path game \
##       res://tools/wallet_smoke.tscn
##   npm run dev:wallet-sign -- <each CODE= it prints>
## It never opens a browser, and as a tool it keeps its session apart from the player's.

const WAIT_SECONDS: float = 120.0
const STEP_SECONDS: float = 0.5


func _ready() -> void:
	_run()


func _run() -> void:
	if not await Online.ensure_signed_in():
		_fail("could not sign a device in")
		return
	var device_account: String = GameApi.account_id
	print("DEVICE=%s" % device_account)
	var failure: String = await _link(device_account)
	if failure.is_empty():
		failure = await _sign_in_fresh(device_account)
	if failure.is_empty():
		failure = await _name_the_account()
	if not failure.is_empty():
		_fail(failure)
		return
	print("WALLET SMOKE PASS")
	get_tree().quit(0)


## Links a wallet to the device account the game signed in with. What went wrong, or nothing.
func _link(device_account: String) -> String:
	var link: WalletSignIn = await _signed(true)
	if link == null:
		return "no wallet signed the link"
	if not await link.confirm():
		return "linking was refused: %s" % link.words
	var linked: Dictionary = await _account()
	print("linked %s to %s" % [linked.get("wallet_address"), linked.get("account_id")])
	if linked.get("account_id") != device_account or linked.get("wallet_address") != link.address:
		return "the account does not hold the wallet that was linked"
	return ""


## Signs a fresh wallet in, and checks the game now plays as that wallet's own account. What went
## wrong, or nothing.
func _sign_in_fresh(device_account: String) -> String:
	var fresh: WalletSignIn = await _signed(false)
	if fresh == null:
		return "no wallet signed the sign-in"
	if not await fresh.confirm():
		return "signing in was refused: %s" % fresh.words
	var signed_in: Dictionary = await _account()
	print(
		"signed in as %s with %s" % [signed_in.get("account_id"), signed_in.get("wallet_address")]
	)
	if (
		GameApi.account_id == device_account
		or signed_in.get("account_id") != GameApi.account_id
		or signed_in.get("wallet_address") != fresh.address
	):
		return "the game is not playing as the wallet's own account"
	return ""


## Chooses a name for the fresh wallet's account, which has none, through the game's own code,
## then checks the server keeps it and refuses a name kept for the game's own people. What went
## wrong, or nothing.
func _name_the_account() -> String:
	if (await _account()).get("username") != null:
		return "a fresh wallet's account already has a name"
	var naming: UsernameChoice = UsernameChoice.new()
	naming.begin("")
	# Consonants without a K can spell nothing on the lists, so the smoke never trips them.
	var wanted: String = "Smoke"
	for i in 6:
		wanted += "bcdfghjlmnpqrstvwxz"[randi() % 19]
	for letter in wanted:
		naming.type_letter(letter)
	if not await naming.save():
		return "the name %s was refused: %s" % [wanted, naming.words]
	var named: Variant = (await _account()).get("username")
	print("named the account %s" % named)
	if named != wanted:
		return "the account does not have the name chosen"
	naming.begin(wanted)
	for letter in "AdminSmoke":
		naming.type_letter(letter)
	if await naming.save():
		return "a name kept for the game's own people was given"
	print("refused AdminSmoke: %s" % naming.words)
	return ""


## Begins a sign-in, or a link when [param link], prints its code, and waits for a wallet to sign
## it. The sign-in, waiting for its player to confirm the wallet, or null.
func _signed(link: bool) -> WalletSignIn:
	var sign_in: WalletSignIn = WalletSignIn.new()
	var path: String = "/v1/auth/wallet/link" if link else "/v1/auth/wallet/start"
	var answer: GameApi.Response = await GameApi.post(path, {})
	if not sign_in.take_started(answer.status, answer.body, link):
		print("the server would not begin a sign-in: %s" % sign_in.words)
		return null
	print("CODE=%s" % sign_in.user_code)
	var waited: float = 0.0
	while sign_in.stage == WalletSignIn.Stage.WAITING and waited < WAIT_SECONDS:
		await sign_in.tick(STEP_SECONDS)
		await get_tree().create_timer(STEP_SECONDS).timeout
		waited += STEP_SECONDS
	if sign_in.stage != WalletSignIn.Stage.CONFIRM:
		print("no wallet signed %s: %s" % [sign_in.user_code, sign_in.words])
		return null
	print("a wallet signed: %s" % sign_in.address)
	return sign_in


func _account() -> Dictionary:
	var answer: GameApi.Response = await GameApi.get_json("/v1/account")
	return answer.body


func _fail(why: String) -> void:
	print("WALLET SMOKE FAIL: %s" % why)
	get_tree().quit(1)
