type PushJob = {
  job_id: number;
  claim: string;
  token: string;
  language: "en" | "bn";
  recipient: string;
  source: "chat" | "rental" | "service" | "announcement";
  event: string;
  alert_id: string;
};

type FirebaseCredential = {
  project_id: string;
  client_email: string;
  private_key: string;
};

const encoder = new TextEncoder();
const tokenEndpoint = "https://oauth2.googleapis.com/token";

function webSafe(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-")
    .replace(/\//g, "_").replace(/=+$/g, "");
}

async function matchesWorkerKey(provided: string, expected: string) {
  const [a, b] = await Promise.all([provided, expected].map(async (key) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(key)))
  ));
  let difference = 0;
  for (let i = 0; i < a.length; i++) difference |= a[i] ^ b[i];
  return difference === 0;
}

let auth: { accessToken: string; expiresAt: number } | undefined;

async function firebaseAccess(credential: FirebaseCredential): Promise<string> {
  if (auth && Date.now() < auth.expiresAt) return auth.accessToken;
  const seconds = Math.floor(Date.now() / 1000);
  const claims = {
    iss: credential.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: tokenEndpoint,
    iat: seconds,
    exp: seconds + 3600,
  };
  const unsigned = [
    webSafe(encoder.encode(JSON.stringify({ alg: "RS256", typ: "JWT" }))),
    webSafe(encoder.encode(JSON.stringify(claims))),
  ].join(".");
  const keyBytes = Uint8Array.from(
    atob(credential.private_key.replace(/-----[^-]+-----|\s/g, "")),
    (c) => c.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey(
    "pkcs8", keyBytes, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, encoder.encode(unsigned));
  const response = await fetch(tokenEndpoint, {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: unsigned + "." + webSafe(new Uint8Array(signature)),
    }),
    signal: AbortSignal.timeout(10_000),
  });
  if (!response.ok) throw new Error("Firebase authorization failed");
  const result = await response.json();
  if (typeof result.access_token !== "string" || typeof result.expires_in !== "number") {
    throw new Error("Firebase returned an invalid authorization response");
  }
  auth = { accessToken: result.access_token, expiresAt: Date.now() + (result.expires_in - 90) * 1000 };
  return auth.accessToken;
}

async function rpc<T>(name: string, params: object): Promise<T> {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const url = Deno.env.get("SUPABASE_URL")!;
  const response = await fetch(url + "/rest/v1/rpc/" + name, {
    method: "POST",
    headers: { apikey: key, Authorization: "Bearer " + key, "content-type": "application/json" },
    body: JSON.stringify(params),
    signal: AbortSignal.timeout(10_000),
  });
  if (!response.ok) throw new Error("Push queue operation failed");
  const body = await response.text();
  return (body ? JSON.parse(body) : null) as T;
}

const titles: Record<string, [string, string]> = {
  pending: ["New booking request", "নতুন বুকিংয়ের অনুরোধ"],
  accepted: ["Booking accepted", "বুকিং গ্রহণ করা হয়েছে"],
  scheduled: ["Appointment scheduled", "সেবার সময় ঠিক হয়েছে"],
  completion_pending: ["Confirm completed work", "কাজ সম্পন্ন হয়েছে কি না নিশ্চিত করুন"],
  reply: ["New reply to a service request", "সেবার অনুরোধে নতুন উত্তর"],
  selected: ["You were selected for a service", "কাজটির জন্য আপনাকে বেছে নেওয়া হয়েছে"],
  chat_message: ["New Griyo message", "Griyo-তে নতুন মেসেজ"],
};
const fallback: Record<PushJob["source"], [string, string]> = {
  chat: titles.chat_message,
  rental: ["New rental match", "ভাড়ার নতুন মিল পাওয়া গেছে"],
  service: ["Service update", "সেবার নতুন খবর"],
  announcement: ["Griyo update", "Griyo-এর খবর"],
};

type Announcement = { title: string; body: string };

async function announcement(id: string): Promise<Announcement> {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const url = new URL("/rest/v1/griyo_announcements", Deno.env.get("SUPABASE_URL")!);
  url.searchParams.set("select", "title,body");
  url.searchParams.set("id", "eq." + id);
  const response = await fetch(url, {
    headers: { apikey: key, Authorization: "Bearer " + key, Accept: "application/vnd.pgrst.object+json" },
    signal: AbortSignal.timeout(10_000),
  });
  if (!response.ok) throw new Error("Announcement unavailable");
  return await response.json() as Announcement;
}

async function deliver(job: PushJob, project: string, token: string, update?: Announcement) {
  const lang = job.language === "en" ? 0 : 1;
  const response = await fetch(
    "https://fcm.googleapis.com/v1/projects/" + encodeURIComponent(project) + "/messages:send",
    {
      method: "POST",
      headers: { Authorization: "Bearer " + token, "content-type": "application/json" },
      body: JSON.stringify({
        message: {
          token: job.token,
          notification: {
            title: update?.title ?? (titles[job.event] ?? fallback[job.source])[lang],
            body: update?.body ?? (lang === 0 ? "Tap to open Griyo." : "Griyo-তে দেখতে ট্যাপ করুন।"),
          },
          android: {
            priority: "HIGH",
            ttl: "3600s",
            notification: { tag: job.source + "-" + job.alert_id },
          },
          data: {
            type: "griyo_supabase",
            source: job.source,
            recipientId: job.recipient,
            alertId: job.alert_id,
          },
        },
      }),
      signal: AbortSignal.timeout(12_000),
    },
  );
  if (response.ok) return "sent";
  const payload = await response.json().catch(() => null);
  const code = payload?.error?.details?.find((d: { errorCode?: string }) => d.errorCode)?.errorCode;
  if (code === "UNREGISTERED" || code === "SENDER_ID_MISMATCH") return "unregistered";
  if (response.status === 400) return "discard";
  if (response.status === 401) auth = undefined;
  return "retry";
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  const workerKey = Deno.env.get("GRIYO_ANDROID_PUSH_WORKER_KEY");
  const provided = request.headers.get("x-griyo-worker");
  if (!workerKey || !provided || !await matchesWorkerKey(provided, workerKey)) {
    return new Response(null, { status: 401 });
  }
  try {
    const configured = Deno.env.get("GRIYO_FCM_CREDENTIAL");
    if (!configured) return new Response(null, { status: 503 });
    const credential = JSON.parse(configured) as FirebaseCredential;
    const token = await firebaseAccess(credential);
    const jobs = await rpc<PushJob[]>("claim_android_pushes", {});
    const updates = new Map<string, Promise<Announcement>>();
    for (let offset = 0; offset < jobs.length; offset += 10) {
      await Promise.all(jobs.slice(offset, offset + 10).map(async (job) => {
        const result = await (async () => {
          let update: Announcement | undefined;
          if (job.source === "announcement") {
            if (!updates.has(job.alert_id)) updates.set(job.alert_id, announcement(job.alert_id));
            update = await updates.get(job.alert_id);
          }
          return deliver(job, credential.project_id, token, update);
        })().catch(() => "retry");
        await rpc("finish_android_push", {
          job: job.job_id, claim: job.claim, sent_token: job.token, result,
        });
      }));
    }
    return Response.json({ processed: jobs.length });
  } catch {
    console.error("Android push worker could not process its queue");
    return new Response(null, { status: 502 });
  }
});
