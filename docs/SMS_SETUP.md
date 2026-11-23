# Supabase phone OTP

The Flutter phone option is off by default. Email sign-in stays available. This implementation handles phone sign-up or sign-in. To keep an existing email account, sign in by email first and use **Profile → Link or change mobile number**. The app uses Supabase's phone-change verification and checks that the verified identity remains the same account. It does not merge an already-registered phone account with an email account. The public profile verification flag is not updated by the client.

## Setup before enabling the Flutter option

1. Confirm the SMS provider can deliver application-to-person messages to Bangladesh, approve the sender, and set a spend alert. The hook currently supports Twilio. Use a separate test project first.
2. Deploy the `send-sms-hook` Edge Function and register its HTTPS URL under Supabase **Authentication → Hooks → Send SMS**. Set its generated signing secret as `SEND_SMS_HOOK_SECRET` in Edge Function secrets.
3. Set `SMS_PROVIDER=twilio`, `TWILIO_ACCOUNT_SID`, `SMS_API_KEY` (Twilio account Auth Token), and `SMS_SENDER_ID` (approved sender) in Edge Function secrets. The function authenticates the incoming hook with Standard Webhooks.
4. Enable the phone provider in that project. Review SMS and verification rate limits, keep the resend interval at 60 seconds or longer, and confirm the provider applies its destination and spend limits. Keep email authentication enabled.
5. Build a test APK with `GRIYO_SUPABASE_PHONE_OTP_ENABLED=true`. Test one fresh number and one returning number, invalid/expired codes, resend cooldown, and email login. Check account recovery before enabling the flag for production.

Local checks use fixtures and a mocked SMS transport. They do not send any SMS.
