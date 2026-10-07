class_name WalletSignIn
extends RefCounted
## One wallet sign-in, from the game's side (decision 0047).
##
## The game never holds a wallet, a key or a signing library:
## 1. It asks the server for a sign-in, shows the short code it is given, and opens the player's
##    browser at the sign-in page, where their wallet signs.
## 2. Every few seconds it asks whether a wallet has signed.
## 3. Once one has, it shows which wallet and asks the player whether it is theirs. Only a yes
##    collects the session, or links the wallet to the account the game is signed in as.
##
## The short code is all the page and the game share, so a stranger holding it could approve it
## with their own wallet. Asking the player, who alone sees the game, is what keeps a stranger's
## wallet off their account. The device code that collects the session never leaves this object.
##
## The steps that reach the server await [GameApi]; what each answer means is in the
## [code]take_[/code] methods, which tests drive with answers of their own.

## Emitted whenever the stage or the words change.
signal changed

enum Stage { IDLE, WAITING, CONFIRM, FINISHING, DONE, FAILED }

## What each answer that ends a sign-in means to the player.
const WORDS: Dictionary = {
	"expired": "The sign-in ran out of time. Start again.",
	"refused": "The sign-in was stopped. Start again.",
	"finished": "That sign-in is already finished.",
	"already_finished": "That sign-in is already finished.",
	"not_approved": "No wallet has signed yet.",
	"wallet_taken":
	"That wallet belongs to another account. Sign in with it instead, or link another wallet.",
	"account_has_wallet": "This account already has a wallet, and an account keeps one.",
	"account_suspended": "That account is suspended.",
	"no_such_sign_in": "The vault has forgotten that sign-in. Start again.",
	"unreachable": "The vault did not answer. Try again in a moment.",
}

## Waits added when the server says the game asks too often.
const SLOWER_SECONDS: float = 2.0

var stage: int = Stage.IDLE
## Whether this sign-in links a wallet to the account rather than signing one in.
var linking: bool = false
var user_code: String = ""
var page_url: String = ""
## The wallet that signed, once one has.
var address: String = ""
## What to tell the player now.
var words: String = ""
## What the server handed back for a finished sign-in, for the game to take as its session.
var session: Dictionary = {}

var _device_code: String = ""
var _interval: float = 3.0
var _until_poll: float = 0.0
var _deadline_msec: int = 0
var _asking: bool = false


## Asks the server for a sign-in, or a link when [param link], and opens the page. Whether it
## began.
func start(link: bool) -> bool:
	var path: String = "/v1/auth/wallet/link" if link else "/v1/auth/wallet/start"
	var answer: GameApi.Response = await GameApi.post(path, {})
	if not take_started(answer.status, answer.body, link):
		return false
	open_page()
	return true


## Opens the sign-in page in the player's browser, for the first time or again.
func open_page() -> void:
	if page_url.begins_with("https://") or page_url.begins_with("http://"):
		OS.shell_open(page_url)


## Asks whether the wallet has signed when [param delta] brings the next question due, and
## gives up when the sign-in runs out of time. Called every frame while the sign-in waits.
func tick(delta: float) -> void:
	if stage != Stage.WAITING or _asking:
		return
	if Time.get_ticks_msec() > _deadline_msec:
		_fail("expired")
		return
	_until_poll -= delta
	if _until_poll > 0.0:
		return
	_asking = true
	var answer: GameApi.Response = await GameApi.post(
		"/v1/auth/wallet/poll", {"device_code": _device_code}
	)
	_asking = false
	take_poll(answer.status, answer.body)
	_until_poll = _interval


## The player confirmed the wallet shown: collects the session, or links the wallet. Whether it
## finished.
func confirm() -> bool:
	if stage != Stage.CONFIRM:
		return false
	stage = Stage.FINISHING
	changed.emit()
	var answer: GameApi.Response = await GameApi.post(
		"/v1/auth/wallet/finish", {"device_code": _device_code, "user_agent": "The Descent (Godot)"}
	)
	if not take_finish(answer.status, answer.body):
		return false
	if not linking:
		Online.adopt_session(session)
	return true


## The player turned the wallet away, or gave up waiting: the sign-in is ended unfinished.
func decline() -> void:
	if _device_code.is_empty():
		return
	var device_code: String = _device_code
	_device_code = ""
	stage = Stage.IDLE
	words = "Nothing was signed in or linked."
	changed.emit()
	await GameApi.post("/v1/auth/wallet/cancel", {"device_code": device_code})


## Takes the server's answer to asking for a sign-in. Whether it began.
func take_started(status: int, body: Dictionary, link: bool) -> bool:
	if status != 201 or not body.has("device_code"):
		_fail(_code_of(status, body))
		return false
	linking = link
	_device_code = str(body.get("device_code", ""))
	user_code = str(body.get("user_code", ""))
	page_url = str(body.get("verification_uri_complete", ""))
	_interval = maxf(1.0, float(body.get("interval", 3)))
	_until_poll = _interval
	_deadline_msec = Time.get_ticks_msec() + int(float(body.get("expires_in", 600)) * 1000.0)
	address = ""
	session = {}
	stage = Stage.WAITING
	words = "Check the page shows this code, then sign with your wallet."
	changed.emit()
	return true


## Takes the server's answer to asking whether the wallet has signed.
func take_poll(status: int, body: Dictionary) -> void:
	if stage != Stage.WAITING:
		return
	if status == 0:
		# The question never arrived; ask again next time rather than give up.
		return
	if status != 200:
		_fail(_code_of(status, body))
		return
	match str(body.get("status", "")):
		"pending":
			pass
		"slow_down":
			_interval += SLOWER_SECONDS
		"approved":
			address = str(body.get("address", ""))
			linking = bool(body.get("linking", linking))
			stage = Stage.CONFIRM
			words = "Is this your wallet? Say no if you do not know it."
			changed.emit()
		var ended:
			_fail(str(ended))


## Takes the server's answer to finishing. Whether it finished.
func take_finish(status: int, body: Dictionary) -> bool:
	if status != 200:
		_fail(_code_of(status, body))
		return false
	_device_code = ""
	session = {} if linking else body
	stage = Stage.DONE
	var wallet: String = short_address(str(body.get("wallet_address", address)))
	words = ("Linked %s to this account." % wallet if linking else "Signed in with %s." % wallet)
	changed.emit()
	return true


## The first six and last four characters of [param wallet], enough to tell one from another.
static func short_address(wallet: String) -> String:
	if wallet.length() <= 12:
		return wallet
	return "%s...%s" % [wallet.substr(0, 6), wallet.substr(wallet.length() - 4)]


func _fail(code: String) -> void:
	_device_code = ""
	stage = Stage.FAILED
	words = str(WORDS.get(code, "Something went wrong. Start again."))
	changed.emit()


static func _code_of(status: int, body: Dictionary) -> String:
	if status == 0:
		return "unreachable"
	return str(body.get("error", "unknown"))
