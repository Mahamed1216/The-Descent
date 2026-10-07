class_name InstanceTicket
extends RefCounted
## A pass into one instance (decision 0053): which account, under which name and in which
## party, may join which instance, and until when.
##
## The service signs it and the instance server checks it, so the instance server never sees a
## player's session and the game cannot vouch for itself. A ticket is
## [code]base64url(payload).base64url(signature)[/code]: the payload is JSON, and the signature
## is HMAC-SHA256 of the payload's base64url text under a secret only the service and the
## instance servers hold. Checking it needs nothing but the secret, so a ticket works on an
## instance server that cannot reach the service.
##
## A ticket lasts minutes at most, whatever it says: one copied out of a log or a screenshot is
## soon worthless.

## The payload's format.
const VERSION: int = 1

## The longest any ticket may last, in seconds from when it was signed to when it expires.
const MAX_LIFETIME: int = 600

## How far ahead of this machine's clock a ticket may say it was signed, in seconds, for clocks
## that disagree a little.
const CLOCK_SKEW: int = 30

## The shortest secret either side will sign or check with, in bytes.
const MIN_SECRET_BYTES: int = 32

## Why a ticket was refused.
const MALFORMED: String = "malformed"
const BAD_SIGNATURE: String = "bad_signature"
const EXPIRED: String = "expired"
const NOT_YET_VALID: String = "not_yet_valid"
const TOO_LONG: String = "too_long"
const WRONG_INSTANCE: String = "wrong_instance"
const NO_SECRET: String = "no_secret"

var account_id: String = ""
var username: String = ""
var party_id: String = ""
var instance_id: String = ""
## When it was signed and when it stops working, in Unix seconds.
var issued_at: int = 0
var expires_at: int = 0


## The result of checking a ticket: the ticket, or why it was refused.
class Checked:
	extends RefCounted

	var ticket: InstanceTicket = null
	var refusal: String = ""

	func is_ok() -> bool:
		return ticket != null


## A signed ticket for [param fields]: [code]account_id[/code], [code]username[/code],
## [code]party_id[/code], [code]instance_id[/code], [code]issued_at[/code] and
## [code]expires_at[/code]. Empty for a secret too short to sign with.
##
## The service mints the real ones (milestone 11c); this is for tests and for development
## against a local instance server, under the same secret.
static func mint(fields: Dictionary, secret: PackedByteArray) -> String:
	if secret.size() < MIN_SECRET_BYTES:
		return ""
	var payload: Dictionary = {
		"v": VERSION,
		"acct": str(fields.get("account_id", "")),
		"name": str(fields.get("username", "")),
		"party": str(fields.get("party_id", "")),
		"inst": str(fields.get("instance_id", "")),
		"iat": int(fields.get("issued_at", 0)),
		"exp": int(fields.get("expires_at", 0)),
	}
	var body: String = to_base64url(JSON.stringify(payload).to_utf8_buffer())
	return body + "." + to_base64url(_sign(body, secret))


## Checks [param text] under [param secret] for the instance [param instance_id] at
## [param now], in Unix seconds.
static func check(text: String, secret: PackedByteArray, instance_id: String, now: int) -> Checked:
	var checked: Checked = Checked.new()
	checked.refusal = _refusal_of(text, secret, instance_id, now)
	if checked.refusal.is_empty():
		checked.ticket = _read(text.get_slice(".", 0))
	return checked


## Why [param text] is no good, or empty when it is.
static func _refusal_of(
	text: String, secret: PackedByteArray, instance_id: String, now: int
) -> String:
	if secret.size() < MIN_SECRET_BYTES:
		return NO_SECRET
	if text.get_slice_count(".") != 2 or text.length() > 2048:
		return MALFORMED
	var body: String = text.get_slice(".", 0)
	var signature: PackedByteArray = from_base64url(text.get_slice(".", 1))
	# Compared in constant time, so how long a wrong guess takes says nothing about the right one.
	if (
		signature.size() != 32
		or not Crypto.new().constant_time_compare(signature, _sign(body, secret))
	):
		return BAD_SIGNATURE
	var ticket: InstanceTicket = _read(body)
	if ticket == null:
		return MALFORMED
	if ticket.instance_id != instance_id:
		return WRONG_INSTANCE
	if ticket.issued_at > now + CLOCK_SKEW:
		return NOT_YET_VALID
	if ticket.expires_at - ticket.issued_at > MAX_LIFETIME:
		return TOO_LONG
	if now >= ticket.expires_at:
		return EXPIRED
	return ""


## The ticket [param body] describes, or null when it is not one.
static func _read(body: String) -> InstanceTicket:
	var parsed: Variant = JSON.parse_string(from_base64url(body).get_string_from_utf8())
	if not parsed is Dictionary:
		return null
	var payload: Dictionary = parsed
	if int(payload.get("v", 0)) != VERSION:
		return null
	for key: String in ["acct", "name", "party", "inst"]:
		if not payload.get(key) is String:
			return null
	var ticket: InstanceTicket = InstanceTicket.new()
	ticket.account_id = payload["acct"]
	ticket.username = payload["name"]
	ticket.party_id = payload["party"]
	ticket.instance_id = payload["inst"]
	ticket.issued_at = int(payload.get("iat", 0))
	ticket.expires_at = int(payload.get("exp", 0))
	if ticket.account_id.is_empty() or ticket.instance_id.is_empty():
		return null
	return ticket


static func _sign(body: String, secret: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, secret, body.to_utf8_buffer())


## [param bytes] as base64url, without padding: what the service's Node side writes.
static func to_base64url(bytes: PackedByteArray) -> String:
	# The engine complains at nothing to write rather than writing nothing.
	if bytes.is_empty():
		return ""
	return (
		Marshalls
		. raw_to_base64(bytes)
		. replace("+", "-")
		. replace("/", "_")
		. trim_suffix("==")
		. trim_suffix("=")
	)


## The bytes [param text] holds as base64url, with or without padding; empty when it holds none.
static func from_base64url(text: String) -> PackedByteArray:
	var standard: String = text.replace("-", "+").replace("_", "/")
	while standard.length() % 4 != 0:
		standard += "="
	# Nothing to read, or not base64 at all: the engine would only complain about either.
	if (
		standard.is_empty()
		or not RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$").search(standard)
	):
		return PackedByteArray()
	return Marshalls.base64_to_raw(standard)
