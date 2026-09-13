import { createDeviceHandler, DeviceError } from "./handler.mjs";

const url = Deno.env.get("SUPABASE_URL") ?? "";
const publicKey = Deno.env.get("SB_PUBLISHABLE_KEY") ??
  Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const secret = Deno.env.get("SUPABASE_SECRET_KEY") ??
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const handler = createDeviceHandler({
  async authenticate(authorization: string, signal: AbortSignal) {
    if (!url || !publicKey || !secret) throw new DeviceError();
    const response = await fetch(`${url}/auth/v1/user`, {
      signal,
      redirect: "error",
      headers: { apikey: publicKey, Authorization: authorization },
    });
    if (!response.ok) {
      throw new DeviceError(
        response.status === 401 || response.status === 403 ? 401 : 503,
      );
    }
    const user = await response.json();
    try {
      // Decode only after Auth verifies this exact token. SQL rechecks the session.
      const payload = authorization.slice(7).split(".")[1].replace(/-/g, "+")
        .replace(/_/g, "/");
      const claims = JSON.parse(
        atob(payload.padEnd(Math.ceil(payload.length / 4) * 4, "=")),
      );
      if (claims.sub !== user.id) throw new Error();
      return { actor: user.id, session: claims.session_id };
    } catch (_) {
      throw new DeviceError(401);
    }
  },
  encryptionKey() {
    return {
      id: Deno.env.get("DEVICE_TOKEN_KEY_ID") ?? "",
      base64: Deno.env.get("DEVICE_TOKEN_ENCRYPTION_KEY") ?? "",
    };
  },
  async register(
    context: {
      actor: string;
      session: string;
      installation: string;
      platform: string;
    },
    encrypted: { envelope: unknown; hash: string },
    signal: AbortSignal,
  ) {
    const headers: Record<string, string> = {
      apikey: secret,
      "Content-Type": "application/json",
    };
    if (!secret.startsWith("sb_secret_")) {
      headers.Authorization = `Bearer ${secret}`;
    }
    const response = await fetch(
      `${url}/rest/v1/rpc/register_notification_device`,
      {
        method: "POST",
        signal,
        redirect: "error",
        headers,
        body: JSON.stringify({
          p_actor: context.actor,
          p_session: context.session,
          p_installation: context.installation,
          p_platform: context.platform,
          p_envelope: encrypted.envelope,
          p_hash: encrypted.hash,
        }),
      },
    );
    if (!response.ok) {
      throw new DeviceError(
        response.status === 401 || response.status === 403 ? 403 : 503,
      );
    }
    return await response.json();
  },
});
Deno.serve(handler);
