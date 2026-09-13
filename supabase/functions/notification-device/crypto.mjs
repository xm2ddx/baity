const encoder = new TextEncoder();
const b64 = (bytes) => btoa(String.fromCharCode(...bytes));
const bytes = (value) => Uint8Array.from(atob(value), (c) => c.charCodeAt(0));
const aad = (context) =>
  encoder.encode(
    JSON.stringify([
      "device-token-v1",
      context.actor,
      context.session,
      context.installation,
      context.platform,
    ]),
  );

export async function encryptDeviceToken(token, context, { id, base64 }) {
  const raw = bytes(base64);
  if (raw.length !== 32 || !/^[A-Za-z0-9_-]{1,32}$/.test(id)) {
    throw new Error("invalid_encryption_configuration");
  }
  const key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, [
    "encrypt",
  ]);
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const ciphertext = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv: nonce, additionalData: aad(context) },
    key,
    encoder.encode(token),
  );
  const digest = new Uint8Array(
    await crypto.subtle.digest("SHA-256", encoder.encode(token)),
  );
  return {
    envelope: {
      version: "aes-gcm-v1",
      key_id: id,
      nonce: b64(nonce),
      ciphertext: b64(new Uint8Array(ciphertext)),
    },
    hash: Array.from(digest, (b) => b.toString(16).padStart(2, "0")).join(""),
  };
}

// Server-only resolver for the future provider. Old keys must be retained until
// envelopes using them are rotated or revoked. AAD prevents cross-device swaps.
export async function decryptDeviceToken(envelope, context, keyring) {
  if (
    envelope?.version !== "aes-gcm-v1" ||
    !Object.hasOwn(keyring, envelope.key_id)
  ) throw new Error("device_token_unavailable");
  try {
    const key = await crypto.subtle.importKey(
      "raw",
      bytes(keyring[envelope.key_id]),
      "AES-GCM",
      false,
      ["decrypt"],
    );
    const raw = await crypto.subtle.decrypt(
      {
        name: "AES-GCM",
        iv: bytes(envelope.nonce),
        additionalData: aad(context),
      },
      key,
      bytes(envelope.ciphertext),
    );
    return new TextDecoder("utf-8", { fatal: true }).decode(raw);
  } catch (_) {
    throw new Error("device_token_unavailable");
  }
}
