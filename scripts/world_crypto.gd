extends RefCounted
## Seals a text with a public RSA key, so only the holder of the private key can read it.
## RSA wraps two fresh random keys; AES-256-CBC encrypts and HMAC-SHA256 authenticates
## (encrypt-then-MAC). The result is a small JSON-friendly dictionary.
const ALGORITHM := "RSA-PKCS1v15+AES-256-CBC+HMAC-SHA256"
const VERSION := 1


static func seal(text: String, public_key: CryptoKey) -> Dictionary:
	var crypto := Crypto.new()
	var keys := crypto.generate_random_bytes(64)
	var iv := crypto.generate_random_bytes(16)
	var wrapped := crypto.encrypt(public_key, keys)
	if wrapped.is_empty(): return {}
	var plain := text.to_utf8_buffer()
	var pad := 16 - plain.size() % 16
	for i in pad: plain.append(pad)
	var aes := AESContext.new()
	if aes.start(AESContext.MODE_CBC_ENCRYPT, keys.slice(0, 32), iv) != OK: return {}
	var cipher := aes.update(plain)
	aes.finish()
	var mac := crypto.hmac_digest(HashingContext.HASH_SHA256, keys.slice(32, 64), iv + cipher)
	return {"v": VERSION, "alg": ALGORITHM, "key": Marshalls.raw_to_base64(wrapped), "iv": Marshalls.raw_to_base64(iv),
		"data": Marshalls.raw_to_base64(cipher), "mac": Marshalls.raw_to_base64(mac)}


## The original text, or "" when the envelope is damaged, altered or for another key.
static func open(envelope: Dictionary, private_key: CryptoKey) -> String:
	if envelope.get("v") != VERSION or envelope.get("alg") != ALGORITHM: return ""
	var crypto := Crypto.new()
	var keys := crypto.decrypt(private_key, Marshalls.base64_to_raw(str(envelope.get("key", ""))))
	var iv := Marshalls.base64_to_raw(str(envelope.get("iv", "")))
	var cipher := Marshalls.base64_to_raw(str(envelope.get("data", "")))
	var mac := Marshalls.base64_to_raw(str(envelope.get("mac", "")))
	if keys.size() != 64 or iv.size() != 16 or cipher.is_empty() or cipher.size() % 16 != 0: return ""
	var expected := crypto.hmac_digest(HashingContext.HASH_SHA256, keys.slice(32, 64), iv + cipher)
	if not crypto.constant_time_compare(expected, mac): return ""
	var aes := AESContext.new()
	if aes.start(AESContext.MODE_CBC_DECRYPT, keys.slice(0, 32), iv) != OK: return ""
	var plain := aes.update(cipher)
	aes.finish()
	var pad: int = plain[-1] if not plain.is_empty() else 0
	if pad < 1 or pad > 16 or pad > plain.size(): return ""
	return plain.slice(0, plain.size() - pad).get_string_from_utf8()
