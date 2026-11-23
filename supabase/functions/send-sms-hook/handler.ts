import { Webhook } from "npm:standardwebhooks@1.0.0";

type SmsPayload = { user?: { phone?: string }; sms?: { otp?: string } };

function reply(status: number, message?: string): Response {
  return Response.json(
    message ? { error: { http_code: status, message } } : {},
    { status },
  );
}

export async function handleSmsRequest(
  request: Request,
  send: typeof fetch = fetch,
): Promise<Response> {
  if (request.method !== "POST") return reply(405, "Method not allowed");

  const hookSecret = Deno.env.get("SEND_SMS_HOOK_SECRET");
  if (!hookSecret) return reply(503, "SMS hook is not configured");
  const body = await request.text();
  if (body.length > 16_384) return reply(413, "Invalid SMS request");

  let payload: SmsPayload;
  try {
    const secret = hookSecret.replace(/^v1,whsec_/, "");
    const webhook = new Webhook(secret);
    payload = webhook.verify(
      body,
      Object.fromEntries(request.headers.entries()),
    ) as SmsPayload;
  } catch {
    return reply(401, "Invalid SMS hook signature");
  }

  const phone = payload?.user?.phone;
  const code = payload?.sms?.otp;
  if (
    typeof phone !== "string" || !/^\+?8801[3-9]\d{8}$/.test(phone) ||
    typeof code !== "string" || !/^\d{6}$/.test(code)
  ) return reply(400, "Invalid SMS destination or code");

  const provider = Deno.env.get("SMS_PROVIDER");
  const account = Deno.env.get("TWILIO_ACCOUNT_SID");
  const key = Deno.env.get("SMS_API_KEY");
  const sender = Deno.env.get("SMS_SENDER_ID");
  if (
    provider !== "twilio" || !account || !/^AC[0-9a-f]{32}$/i.test(account) ||
    !key || !sender
  ) return reply(503, "SMS provider is not configured");

  try {
    const response = await send(
      `https://api.twilio.com/2010-04-01/Accounts/${account}/Messages.json`,
      {
        method: "POST",
        headers: { authorization: `Basic ${btoa(`${account}:${key}`)}` },
        body: new URLSearchParams({
          To: phone.startsWith("+") ? phone : `+${phone}`,
          From: sender,
          Body: `Griyo verification code: ${code}`,
        }),
        redirect: "error",
        signal: AbortSignal.timeout(3500),
      },
    );
    await response.body?.cancel();
    return response.ok ? reply(200) : reply(502, "SMS delivery failed");
  } catch {
    return reply(502, "SMS delivery failed");
  }
}
