import { Webhook } from "npm:standardwebhooks@1.0.0";
import { handleSmsRequest } from "./handler.ts";

Deno.test("only signed Bangladesh OTP requests reach the configured provider", async () => {
  const secret = btoa("fixture-only-secret-with-at-least-thirty-characters");
  const environment: Record<string, string> = {
    SEND_SMS_HOOK_SECRET: `v1,whsec_${secret}`,
    SMS_PROVIDER: "twilio",
    TWILIO_ACCOUNT_SID: "AC00000000000000000000000000000000",
    SMS_API_KEY: "fixture-only-token",
    SMS_SENDER_ID: "Griyo",
  };
  const previous = Object.keys(environment).map((key) =>
    [key, Deno.env.get(key)] as const
  );
  for (const [key, value] of Object.entries(environment)) {
    Deno.env.set(key, value);
  }

  try {
    let sends = 0;
    const send: typeof fetch = async (_url, request) => {
      sends++;
      const fields = request?.body;
      if (
        !(fields instanceof URLSearchParams) ||
        fields.get("To") !== "+8801712345678"
      ) {
        throw new Error("Incorrect destination");
      }
      return new Response(null, { status: 201 });
    };
    const webhook = new Webhook(secret);
    const url = "https://test.invalid/send-sms-hook";
    function signed(body: string): Request {
      const now = new Date();
      const id = "event_fixture";
      return new Request(url, {
        method: "POST",
        body,
        headers: {
          "webhook-id": id,
          "webhook-timestamp": Math.floor(now.getTime() / 1000).toString(),
          "webhook-signature": webhook.sign(id, now, body),
        },
      });
    }
    const body = JSON.stringify({
      user: { phone: "8801712345678" },
      sms: { otp: "123456" },
    });
    const unsigned = await handleSmsRequest(
      new Request(url, { method: "POST", body }),
      send,
    );
    if (unsigned.status !== 401 || sends !== 0) {
      throw new Error("Unsigned delivery allowed");
    }
    const invalid = await handleSmsRequest(
      signed('{"user":{"phone":"+12025550111"},"sms":{"otp":"123456"}}'),
      send,
    );
    if (invalid.status !== 400 || sends !== 0) {
      throw new Error("Invalid destination allowed");
    }
    const valid = await handleSmsRequest(signed(body), send);
    if (valid.status !== 200 || Number(sends) !== 1) {
      throw new Error("Signed request not delivered");
    }
  } finally {
    for (const [key, value] of previous) {
      if (value == null) Deno.env.delete(key);
      else Deno.env.set(key, value);
    }
  }
});
