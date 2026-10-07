class_name VaultFlow
extends RefCounted
## One withdrawal, from the game's side (decision 0051): choosing it, confirming it, and
## following it until it arrives in the player's wallet.
##
## The game never holds a wallet, a key or a signing library:
## 1. Two clicks here: the amount is chosen, then confirmed.
## 2. The server writes the withdrawal and hands back a short code. The player's browser opens
##    at the withdrawal page, where their linked wallet signs exactly that withdrawal.
## 3. The game asks after it every few seconds until it arrives, or is turned down, or nobody
##    signs it.
##
## The steps that reach the server await [GameApi]; what each answer means is in the
## [code]take_[/code] methods, which tests drive with answers of their own.

## Emitted whenever the stage or the words change.
signal changed

enum Stage { NONE, CHOOSING, CONFIRMING, ASKING, SIGNING, FOLLOWING, DONE, FAILED }

## What each refusal of a withdrawal means to the player.
const WORDS: Dictionary = {
	"no_vault": "Withdrawals are not open on this server.",
	"withdrawals_paused":
	"Withdrawals are paused while the books are checked against the chain. Your coin is safe.",
	"no_wallet": "Link a wallet to this account first, in WALLET.",
	"wallet_on_hold": "A newly linked wallet waits 72 hours before it can withdraw.",
	"too_small": "Withdraw at least one token.",
	"over_limit": "That is more than one withdrawal may take.",
	"over_daily_limit": "That would pass this account's limit for today.",
	"over_global_limit": "Withdrawals have reached today's limit for everyone. Try tomorrow.",
	"insufficient_funds": "The account does not hold that much.",
	"unreachable": "The vault did not answer. Try again in a moment.",
}

## What each of a withdrawal's statuses means, in few words.
const STATUS_WORDS: Dictionary = {
	"awaiting_signature": "to be signed",
	"review": "a person looks",
	"approved": "on its way",
	"sent": "sent",
	"finished": "arrived",
	"cancelled": "turned down",
	"expired": "not signed",
}

## How often a withdrawal under way is asked after, in seconds.
const POLL_SECONDS: float = 3.0
## The most digits an amount may have: more than the whole supply.
const MOST_DIGITS: int = 10

var stage: int = Stage.NONE
## What to tell the player now.
var words: String = ""
## The withdrawal being chosen, as whole tokens typed.
var amount: String = ""
## The withdrawal under way, as the server said it.
var withdrawal_id: String = ""
var user_code: String = ""
var page_url: String = ""
var status: String = ""
var transaction_url: String = ""

## What the vault holds and allows, which the amount is checked against.
var _book: VaultBook
var _key: String = ""
var _until_poll: float = 0.0
var _asking: bool = false


func _init(book: VaultBook) -> void:
	_book = book


## Begins choosing an amount to withdraw.
func begin() -> void:
	amount = ""
	words = ""
	stage = Stage.CHOOSING
	changed.emit()


## Types [param digit] onto the amount being chosen.
func type_digit(digit: String) -> void:
	if stage != Stage.CHOOSING or digit.length() != 1 or not "0123456789".contains(digit):
		return
	if amount.length() >= MOST_DIGITS or (amount.is_empty() and digit == "0"):
		return
	amount += digit
	words = ""
	changed.emit()


## Takes the last digit off the amount being chosen.
func erase() -> void:
	if stage != Stage.CHOOSING or amount.is_empty():
		return
	amount = amount.substr(0, amount.length() - 1)
	changed.emit()


## Chooses the most this account may withdraw now.
func choose_most() -> void:
	if stage != Stage.CHOOSING:
		return
	var most: int = _book.most_allowed()
	amount = str(most) if most > 0 else ""
	words = ""
	changed.emit()


## Why the amount chosen cannot be withdrawn, or empty when it can.
func amount_problem() -> String:
	var problem: String = ""
	var tokens: int = int(amount) if not amount.is_empty() else 0
	var held: int = VaultMoney.whole(_book.balance, _book.decimals)
	if tokens < 1:
		problem = "Type how many tokens to withdraw."
	elif tokens > held:
		problem = "The account holds %s in the game." % VaultMoney.grouped(held)
	elif tokens > _book.per_withdrawal:
		problem = "One withdrawal takes at most %s." % VaultMoney.grouped(_book.per_withdrawal)
	elif tokens > _book.left_today():
		problem = (
			"%s is left of today's %s."
			% [VaultMoney.grouped(_book.left_today()), VaultMoney.grouped(_book.per_day)]
		)
	return problem


## The first click: the amount chosen is looked at once more before anything is asked.
func review() -> void:
	if stage != Stage.CHOOSING:
		return
	var problem: String = amount_problem()
	if not problem.is_empty():
		words = problem
		changed.emit()
		return
	# One key for this withdrawal, so asking again after a lost answer finds the same one.
	_key = GameApi.new_key()
	words = ""
	stage = Stage.CONFIRMING
	changed.emit()


## The second click: asks the server for the withdrawal, and opens the page the wallet signs on.
## Whether it was asked.
func confirm() -> bool:
	if stage != Stage.CONFIRMING:
		return false
	stage = Stage.ASKING
	changed.emit()
	var answer: GameApi.Response = await GameApi.post(
		"/v1/wallet/withdrawals", {"tokens": amount}, _key
	)
	if not take_asked(answer.status, answer.body):
		return false
	open_page()
	return true


## Back from choosing or confirming, with nothing asked.
func back_out() -> void:
	if stage == Stage.CHOOSING or stage == Stage.CONFIRMING:
		stage = Stage.NONE
		words = ""
		changed.emit()


## Stops following a withdrawal. One nobody signed is forgotten by the server after ten minutes,
## and one that was signed goes on regardless.
func stop_following() -> void:
	withdrawal_id = ""
	words = ""
	stage = Stage.NONE
	changed.emit()


## Takes the server's answer to asking for the withdrawal. Whether it was asked.
func take_asked(answer_status: int, body: Dictionary) -> bool:
	if answer_status != 201 or not body.has("id"):
		_fail(str(WORDS.get(_code_of(answer_status, body), "Something went wrong. Try again.")))
		return false
	withdrawal_id = str(body.get("id", ""))
	user_code = str(body.get("user_code", ""))
	page_url = str(body.get("verification_uri_complete", ""))
	status = str(body.get("status", ""))
	transaction_url = ""
	_until_poll = POLL_SECONDS
	words = "Check the page shows this code, then sign with your linked wallet."
	stage = Stage.SIGNING
	changed.emit()
	return true


## Opens the withdrawal page in the player's browser, for the first time or again.
func open_page() -> void:
	open_link(page_url)


## Opens the withdrawal, once it is sent, in the chain's explorer.
func open_transaction() -> void:
	open_link(transaction_url)


## Asks after the withdrawal under way when [param delta] brings the next question due. Called
## every frame while the vault page is open. Whether it has just arrived.
func tick(delta: float) -> bool:
	if (stage != Stage.SIGNING and stage != Stage.FOLLOWING) or _asking:
		return false
	_until_poll -= delta
	if _until_poll > 0.0:
		return false
	_asking = true
	var answer: GameApi.Response = await GameApi.get_json(
		"/v1/wallet/withdrawals/%s" % withdrawal_id
	)
	_asking = false
	_until_poll = POLL_SECONDS
	take_followed(answer.status, answer.body)
	return stage == Stage.DONE


## Takes the server's answer to asking after the withdrawal under way.
func take_followed(answer_status: int, body: Dictionary) -> void:
	if stage != Stage.SIGNING and stage != Stage.FOLLOWING:
		return
	if answer_status != 200:
		# Not arrived, or not answered: ask again next time rather than give up on it.
		return
	status = str(body.get("status", ""))
	var link: Variant = body.get("explorer_url", null)
	transaction_url = str(link) if link is String else ""
	match status:
		"review":
			_follow(
				(
					"Signed. A person looks at large withdrawals, and those from new accounts,"
					+ " before they go. This page shows when it is sent."
				)
			)
		"approved":
			_follow("Signed. It is on its way to your wallet.")
		"sent":
			_follow(
				(
					"Sent. It counts once the chain makes it final, about a quarter of an hour"
					+ " on Robinhood Chain."
				)
			)
		"finished":
			words = "Arrived in your wallet."
			stage = Stage.DONE
			changed.emit()
		"cancelled":
			_fail("A person turned it down, and the coin is back in the game.")
		"expired":
			_fail("Nobody signed it within ten minutes. Start again.")


## Opens [param url] in the player's browser, if it is a web address.
static func open_link(url: String) -> void:
	if url.begins_with("https://") or url.begins_with("http://"):
		OS.shell_open(url)


func _follow(said: String) -> void:
	words = said
	stage = Stage.FOLLOWING
	changed.emit()


func _fail(said: String) -> void:
	withdrawal_id = ""
	words = said
	stage = Stage.FAILED
	changed.emit()


static func _code_of(answer_status: int, body: Dictionary) -> String:
	if answer_status == 0:
		return "unreachable"
	return str(body.get("error", "unknown"))
