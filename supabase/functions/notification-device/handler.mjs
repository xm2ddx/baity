import { encryptDeviceToken } from "./crypto.mjs";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
export class DeviceError extends Error {
  constructor(status = 503) {
    super("device_request_failed");
    this.status = status;
  }
}
const respond = (status, body) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });

export function createDeviceHandler(ports, { timeoutMs = 15000 } = {}) {
  return async (request) => {
    if (request.method !== "POST") {
      return respond(405, { error: "method_not_allowed" });
    }
    const authorization = request.headers.get("Authorization") ?? "";
    if (!/^Bearer \S+$/i.test(authorization)) {
      return respond(401, { error: "unauthenticated" });
    }
    if (
      !request.headers.get("Content-Type")?.toLowerCase().startsWith(
        "application/json",
      )
    ) return respond(415, { error: "invalid_content_type" });
    const abort = new AbortController();
    let timer;
    const expired = new Promise((_, reject) => {
      timer = setTimeout(() => {
        abort.abort();
        reject(new DeviceError());
      }, timeoutMs);
    });
    const bounded = (promise) => Promise.race([promise, expired]);
    try {
      const identity = await bounded(
        ports.authenticate(authorization, abort.signal),
      );
      if (
        !UUID.test(identity?.actor ?? "") || !UUID.test(identity?.session ?? "")
      ) throw new DeviceError(401);
      const read = async () => {
        const reader = request.body?.getReader();
        if (!reader) throw new DeviceError(400);
        const chunks = [];
        let size = 0;
        const cancel = () => {
          reader.cancel().catch(() => {});
        };
        abort.signal.addEventListener("abort", cancel, { once: true });
        try {
          while (true) {
            const { done, value } = await reader.read();
            if (done) break;
            size += value.byteLength;
            if (size > 12000) {
              await reader.cancel();
              throw new DeviceError(413);
            }
            chunks.push(value);
          }
        } finally {
          abort.signal.removeEventListener("abort", cancel);
          reader.releaseLock();
        }
        const raw = new Uint8Array(size);
        let offset = 0;
        for (const chunk of chunks) {
          raw.set(chunk, offset);
          offset += chunk.length;
        }
        try {
          return JSON.parse(
            new TextDecoder("utf-8", { fatal: true }).decode(raw),
          );
        } catch (_) {
          throw new DeviceError(400);
        }
      };
      const body = await bounded(read());
      if (
        !body || typeof body !== "object" || Array.isArray(body) ||
        Object.keys(body).some((k) =>
          !["installation", "platform", "token"].includes(k)
        ) ||
        !UUID.test(body.installation ?? "") ||
        !["android", "ios"].includes(body.platform) ||
        typeof body.token !== "string" || !/^\S{32,4096}$/.test(body.token) ||
        !/^[\x21-\x7e]+$/.test(body.token)
      ) throw new DeviceError(400);
      const context = {
        ...identity,
        installation: body.installation,
        platform: body.platform,
      };
      const encrypted = await bounded(
        encryptDeviceToken(
          body.token,
          context,
          await bounded(ports.encryptionKey()),
        ),
      );
      const id = await bounded(
        ports.register(context, encrypted, abort.signal),
      );
      if (!UUID.test(id ?? "")) throw new DeviceError();
      return respond(200, { id });
    } catch (error) {
      return respond(error instanceof DeviceError ? error.status : 503, {
        error: "device_request_failed",
      });
    } finally {
      clearTimeout(timer);
    }
  };
}
