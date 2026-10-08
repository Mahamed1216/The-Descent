class_name VaultBook
extends RefCounted
## What the vault page shows (decision 0051), as the server says it: the coin in the game, what
## the linked wallet holds, the vault's address, the deposits and withdrawals so far, and the
## limits on withdrawing.
##
## Nothing here decides a balance; it only shows the server's. A deposit is made in the player's
## own wallet, sending to the vault's address, and the server's indexer credits it once the
## chain makes it final.
##
## [method refresh] awaits [GameApi]; what each answer means is in the [code]take_[/code]
## methods, which tests drive with answers of their own.

## Emitted whenever anything shown changes.
signal changed

## Whether the server is being asked.
var loading: bool = false
## What to tell the player, such as that the address is copied; empty for the warnings.
var words: String = ""

## The chain, from the server: the vault's address, the explorer, and the token's decimals.
var vault: String = ""
var explorer: String = ""
var decimals: int = 18
## The account's linked wallet, or empty.
var wallet: String = ""
## The name other players see (decision 0052), or empty while the account has none; and the skulls
## shown beside it (decision 0056): games of red left in x, of purple in y.
var username: String = ""
var skulls: Vector2i = Vector2i.ZERO
## In base units, as decimal strings: the coin in the game, what the wallet holds on chain, and
## what the entry needs it to hold.
var balance: String = "0"
var held: String = "0"
var required: String = "0"
## Newest first, as the server lists them.
var deposits: Array[Dictionary] = []
var withdrawals: Array[Dictionary] = []
## The limits, in whole tokens, and what the account withdrew today, in base units.
var per_withdrawal: int = 0
var per_day: int = 0
var withdrawn_today: String = "0"
## When a newly linked wallet may first withdraw, or empty.
var hold_until: String = ""
## Whether the server takes withdrawals now: a vault is set and nothing is paused.
var available: bool = false


## Asks the server for everything the vault page shows.
func refresh() -> void:
	if not Online.is_online():
		return
	loading = true
	changed.emit()
	var chain: GameApi.Response = await GameApi.get_json("/v1/chain")
	take_chain(chain.status, chain.body)
	var account: GameApi.Response = await GameApi.get_json("/v1/account")
	take_account(account.status, account.body)
	var money: GameApi.Response = await GameApi.get_json("/v1/economy/balance")
	take_balance(money.status, money.body)
	var came: GameApi.Response = await GameApi.get_json("/v1/wallet/deposits")
	take_deposits(came.status, came.body)
	var went: GameApi.Response = await GameApi.get_json("/v1/wallet/withdrawals")
	take_withdrawals(went.status, went.body)
	loading = false
	changed.emit()


func take_chain(status: int, body: Dictionary) -> void:
	if status != 200:
		return
	vault = _text_or_empty(body.get("vault", null))
	explorer = _text_or_empty(body.get("explorer", null))
	decimals = int(body.get("decimals", decimals))
	changed.emit()


func take_account(status: int, body: Dictionary) -> void:
	if status != 200:
		return
	wallet = _text_or_empty(body.get("wallet_address", null))
	username = _text_or_empty(body.get("username", null))
	var marks: Dictionary = body.get("skulls", {}) if body.get("skulls") is Dictionary else {}
	skulls = Vector2i(
		clampi(int(marks.get("red", 0)), 0, 3), clampi(int(marks.get("purple", 0)), 0, 10)
	)
	changed.emit()


func take_balance(status: int, body: Dictionary) -> void:
	if status != 200:
		return
	balance = VaultMoney.digits_of(body.get("balance", "0"))
	var entry: Dictionary = body.get("entry", {}) as Dictionary
	held = VaultMoney.digits_of(entry.get("held", "0"))
	required = VaultMoney.digits_of(entry.get("required", "0"))
	changed.emit()


func take_deposits(status: int, body: Dictionary) -> void:
	if status != 200:
		return
	deposits.assign(body.get("deposits", []))
	changed.emit()


func take_withdrawals(status: int, body: Dictionary) -> void:
	if status != 200:
		return
	withdrawals.assign(body.get("withdrawals", []))
	var rules: Dictionary = body.get("rules", {}) as Dictionary
	per_withdrawal = int(str(rules.get("per_withdrawal", "0")))
	per_day = int(str(rules.get("per_day", "0")))
	withdrawn_today = VaultMoney.digits_of(body.get("withdrawn_today", "0"))
	hold_until = _text_or_empty(body.get("hold_until", null))
	available = bool(body.get("available", false))
	changed.emit()


## The most this account may withdraw now, in whole tokens: what it holds in the game, within
## one withdrawal's limit and what is left of today's.
func most_allowed() -> int:
	return mini(VaultMoney.whole(balance, decimals), mini(per_withdrawal, left_today()))


## What is left of today's limit, in whole tokens.
func left_today() -> int:
	return maxi(0, per_day - VaultMoney.whole(withdrawn_today, decimals))


## How much the wallet may send to the vault and still hold what the entry needs, in whole
## tokens; zero when it holds no more than that.
func spare_to_deposit() -> int:
	return maxi(0, VaultMoney.whole(held, decimals) - VaultMoney.whole(required, decimals))


## Why a withdrawal cannot be begun now, or empty when it can.
func withdraw_problem() -> String:
	var problem: String = ""
	if not Online.is_online():
		problem = "The vault needs the game online."
	elif wallet.is_empty():
		problem = "Link a wallet to this account first, in WALLET."
	elif not hold_until.is_empty():
		problem = (
			"A newly linked wallet may first withdraw at %s UTC." % VaultMoney.when(hold_until)
		)
	elif vault.is_empty():
		problem = "Withdrawals are not open on this server."
	elif not available:
		problem = "Withdrawals are not open just now. Your coin is safe in the game."
	elif most_allowed() < 1:
		problem = "There is nothing this account may withdraw today."
	return problem


## Copies the vault's address, for the player to paste into their own wallet.
func copy_vault() -> void:
	if vault.is_empty():
		return
	DisplayServer.clipboard_set(vault)
	words = "The vault's address is copied. Send to it only from your linked wallet."
	changed.emit()


## Opens the vault in the chain's explorer.
func open_vault_in_explorer() -> void:
	if not explorer.is_empty() and not vault.is_empty():
		VaultFlow.open_link("%s/address/%s" % [explorer, vault])


static func _text_or_empty(value: Variant) -> String:
	return str(value) if value is String else ""
