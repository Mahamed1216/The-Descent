class_name EconomyRequest
extends RefCounted
## One spend or credit, which may already be answered or may be in flight.
##
## The seam that lets [LocalEconomyProvider] stay instant while
## [RemoteEconomyProvider] takes a round trip, without the calling code caring
## which it is talking to. Every caller writes the same two lines:
##
## [codeblock]
## var request: EconomyRequest = economy.spend(price, &"repair", key)
## var result: EconomyResult = await request.settled()
## [/codeblock]
##
## [b]Why not simply await the call.[/b] `await` on a function that is not a
## coroutine returns immediately, so a synchronous provider works — but a
## provider that becomes asynchronous later would silently start returning a
## half-finished value to callers written against the old shape. The object
## makes the wait explicit and impossible to forget.
##
## [b]Why not a signal on the provider.[/b] A provider-level `spend_finished`
## signal cannot tell two requests apart, and the hub can have a repair and an
## upgrade in flight at once. One object per request can.
##
## [method settled] handles the case that breaks naive awaits: a local provider
## answers before the caller has awaited anything, so awaiting the signal would
## wait for an emission that already happened and never return.

## Emitted once, when the answer arrives.
signal completed(result: EconomyResult)

var _result: EconomyResult = null


## An already-answered request, for a provider that does not need to wait.
static func answered(result: EconomyResult) -> EconomyRequest:
	var request: EconomyRequest = EconomyRequest.new()
	request._result = result
	return request


## Whether the answer is already here.
func is_settled() -> bool:
	return _result != null


## The answer, waiting for it only if it has not arrived.
##
## The guard is the whole point: a synchronous provider has already filled this
## in, and awaiting a signal that has been and gone would hang the caller for
## ever.
func settled() -> EconomyResult:
	if _result != null:
		return _result
	return await completed


## Delivers the answer. Called by whatever is carrying out the request.
func complete(result: EconomyResult) -> void:
	if _result != null:
		# Answered twice. Ignored rather than trusted, because a second answer
		# to a spend would be a second opinion on whether a player was charged.
		Log.error("Economy", "a request was answered twice; the first answer stands")
		return
	_result = result if result != null else EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0)
	completed.emit(_result)
