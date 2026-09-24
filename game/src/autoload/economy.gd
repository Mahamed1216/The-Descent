extends Node
## Which economy the game is playing against.
##
## One provider for the whole session, rather than one per screen. The hub used
## to build its own [LocalEconomyProvider] in `_ready`, which meant a second
## screen would have built a second one, and two providers over one balance is
## two opinions about what a player owns.
##
## [b]The choice is made once, here.[/b] With a server configured the game plays
## against it and the client decides nothing. Without one it plays against the
## local save file, which is what `CLAUDE.md` requires of the vertical slice:
## "Core gameplay must be testable without a wallet or live blockchain." The
## whole Godot suite runs in that mode with no network at all.
##
## [b]Offline is not a way to get rich.[/b] Signed in, the local file is a cache
## and the server is the truth; a player who edits it changes nothing that
## anybody else can see. The offline provider is for development and for tests,
## and decision 0012 says so in the place it belongs.

## Emitted whenever the balance changes, whichever provider is behind it.
signal balance_changed(balance: int)

var _provider: EconomyProvider = null


func _ready() -> void:
	# Deferred, because Profile and GameApi are autoloads too and the order they
	# become ready in is not something this should depend on.
	call_deferred("_choose")


## The provider everything spends through.
##
## Re-chosen when the local one has gone stale. Loading a save replaces the
## [PlayerProfile] object, and a provider still holding the old one reports the
## balance of a game nobody is playing any more — which is exactly what happened
## the first time this autoload existed.
func provider() -> EconomyProvider:
	if _provider == null or _is_stale():
		_choose()
	return _provider


## Whether the server is deciding, rather than this machine.
func is_authoritative() -> bool:
	return _provider is RemoteEconomyProvider


## Replaces the provider. For tests, and for signing in or out mid-session.
func use(replacement: EconomyProvider) -> void:
	if _provider != null and _provider.balance_changed.is_connected(_on_balance_changed):
		_provider.balance_changed.disconnect(_on_balance_changed)

	_provider = replacement
	if _provider != null:
		_provider.balance_changed.connect(_on_balance_changed)


## Whether the local provider is bound to a profile that is no longer the one
## in play.
func _is_stale() -> bool:
	var local: LocalEconomyProvider = _provider as LocalEconomyProvider
	return local != null and local.get_profile() != Profile.data


func _choose() -> void:
	if _provider != null and not _is_stale():
		return

	var api: Node = get_node_or_null("/root/GameApi")
	if api != null and api.is_signed_in():
		use(RemoteEconomyProvider.new(api))
		Log.info("Economy", "the server owns the balance")
		return

	use(LocalEconomyProvider.new(Profile.data))
	Log.info("Economy", "offline: this machine owns the balance")


func _on_balance_changed(balance: int) -> void:
	balance_changed.emit(balance)
