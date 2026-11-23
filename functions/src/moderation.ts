import {createHash} from "node:crypto";
import {getAuth} from "firebase-admin/auth";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {CallableRequest, HttpsError, onCall} from "firebase-functions/v2/https";

const options = {region: "asia-south1"};
const targets = {
  property: {collection: "posts", owner: "ownerId", post: true},
  looking_for: {
    collection: "looking_for_posts", owner: "userId", post: true,
  },
  service: {collection: "service_posts", owner: "providerId", post: true},
  user_profile: {
    collection: "public_profiles", owner: "uid", post: false,
  },
  service_provider: {
    collection: "provider_profiles", owner: "providerId", post: false,
  },
} as const;

const reasons = [
  "fraud", "incorrect", "spam", "inappropriate", "unavailable", "other",
  "harassment",
];

type TargetKind = keyof typeof targets;
type Data = Record<string, unknown>;

/**
 * @param {unknown} value Untrusted callable or document data.
 * @return {Data} A plain record or an empty object.
 */
function record(value: unknown): Data {
  return value && typeof value === "object" && !Array.isArray(value) ?
    value as Data : {};
}

/**
 * @param {unknown} value An optional text value.
 * @param {number} max Maximum returned length.
 * @return {string} Normalized and bounded text.
 */
function text(value: unknown, max = 1000): string {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

/**
 * @param {unknown} value User-supplied or historical document ID.
 * @return {string} Single Firestore path component.
 */
function documentId(value: unknown): string {
  if (typeof value !== "string" || !value || value.includes("/") ||
      value === "." || value === ".." || Buffer.byteLength(value) > 1500) {
    throw new HttpsError("invalid-argument", "Invalid record identifier.");
  }
  return value;
}

/**
 * @param {unknown} value Target type.
 * @return {TargetKind} One of the explicitly supported target types.
 */
function targetKind(value: unknown): TargetKind {
  if (typeof value !== "string" ||
      !Object.prototype.hasOwnProperty.call(targets, value)) {
    throw new HttpsError("invalid-argument", "Unsupported report target.");
  }
  return value as TargetKind;
}

/**
 * @param {CallableRequest} call Firebase callable context.
 * @return {string} Verified user UID.
 */
function requireUser(call: CallableRequest): string {
  if (!call.auth || call.auth.token.firebase.sign_in_provider === "anonymous") {
    throw new HttpsError("unauthenticated", "Sign in to continue.");
  }
  return call.auth.uid;
}

/**
 * @param {CallableRequest} call Firebase callable context.
 * @return {Promise<string>} Verified moderator UID.
 */
async function requireModerator(call: CallableRequest): Promise<string> {
  const uid = requireUser(call);
  if (call.auth?.token.griyoModerator !== true) {
    throw new HttpsError("permission-denied", "Moderator access is required.");
  }
  const account = await getAuth().getUser(uid);
  if (account.disabled || account.customClaims?.griyoModerator !== true) {
    throw new HttpsError("permission-denied", "Moderator access was removed.");
  }
  return uid;
}

/**
 * @param {TargetKind} kind Report target type.
 * @param {string} id Report target ID.
 * @return {object} Public and archived references for that target.
 */
function targetRefs(kind: TargetKind, id: string) {
  const db = getFirestore();
  return {
    live: db.collection(targets[kind].collection).doc(id),
    archive: db.collection("moderated_posts").doc(kind)
      .collection("posts").doc(id),
  };
}

/**
 * @param {TargetKind} kind Report target type.
 * @param {Data} data Current target data.
 * @return {object} Public content useful for moderation.
 */
function evidence(kind: TargetKind, data: Data) {
  const location = record(data.location);
  const media = record(data.media);
  const photos = [media.imageUrls, data.imageUrls, data.images, data.photos]
    .filter(Array.isArray).flat();
  const images = photos.slice(0, 30)
    .map((value) => text(value, 2000))
    .filter(isTrustedImage).slice(0, 8);
  return {
    title: text(data.title || data.displayName || data.providerName ||
      data.businessName || data.category, 220),
    description: text(data.description || data.bio, 3000),
    area: text(data.serviceArea, 160) || text(data.location, 160) ||
      text(location.area || location.district, 160),
    category: text(data.category || data.lookingFor || data.propertyType, 120),
    rent: kind === "property" &&
        ["number", "string"].includes(typeof data.rent) ?
      String(data.rent).slice(0, 50) : "",
    kind,
    images,
  };
}

/**
 * @param {string} value Evidence photo URL.
 * @return {boolean} Whether it uses a known app media host.
 */
function isTrustedImage(value: string): boolean {
  try {
    const url = new URL(value);
    return url.protocol === "https:" && !url.username && !url.password &&
        !url.port && [
      "res.cloudinary.com",
      "firebasestorage.googleapis.com",
      "storage.googleapis.com",
    ].includes(url.hostname);
  } catch {
    return false;
  }
}

/**
 * Fingerprints reviewable content. Counters can change while a moderator reads.
 *
 * @param {TargetKind} kind Report target type.
 * @param {Data} data Current target data.
 * @return {string} Version for the moderator to confirm.
 */
function version(kind: TargetKind, data: Data): string {
  return createHash("sha256").update(JSON.stringify([
    evidence(kind, data),
    data.status,
    data[targets[kind].owner],
  ])).digest("hex");
}

/**
 * @param {Data} report A new or legacy report document.
 * @return {object} Target identity stored in the report.
 */
function reportTarget(report: Data) {
  const kind = targetKind(report.targetType || report.postType);
  const id = documentId(report.targetId ||
    (targets[kind].post ? report.postId : report.reportedUserId));
  return {kind, id};
}

/**
 * Saves a participant's chat report and only the selected incoming message.
 *
 * @param {string} uid Reporting participant.
 * @param {string} id Conversation id.
 * @param {unknown} selectedMessage Optional message id.
 * @param {string} reason User-selected reason code.
 * @param {string} details Optional text supplied by the reporter.
 * @return {Promise<object>} Duplicate or newly saved report.
 */
async function submitChatReport(
  uid: string,
  id: string,
  selectedMessage: unknown,
  reason: string,
  details: string,
) {
  const db = getFirestore();
  const chatRef = db.collection("conversations").doc(id);
  const messageId = selectedMessage == null ?
    null : documentId(selectedMessage);
  const key = createHash("sha256")
    .update(JSON.stringify([uid, "chat", id, messageId])).digest("hex");
  const ref = db.collection("reports").doc(key);

  return db.runTransaction(async (transaction) => {
    const existing = await transaction.get(ref);
    if (existing.exists) return {duplicate: true};

    const chat = (await transaction.get(chatRef)).data();
    const participants: unknown = chat?.participants;
    if (!Array.isArray(participants) || participants.length !== 2 ||
        !participants.includes(uid)) {
      throw new HttpsError("not-found", "Chat is unavailable.");
    }
    const peer = participants.find((participant) => participant !== uid);
    if (typeof peer !== "string" || !peer) {
      throw new HttpsError("not-found", "Chat is unavailable.");
    }
    const message = messageId ? (await transaction.get(
      chatRef.collection("messages").doc(messageId),
    )).data() : null;
    if (messageId && (!message || message.senderId !== peer)) {
      throw new HttpsError("not-found", "Message is unavailable.");
    }

    const now = FieldValue.serverTimestamp();
    transaction.create(ref, {
      targetType: "chat",
      targetId: id,
      targetTitle: text(chat?.postTitle, 220),
      reportedUserId: peer,
      reporterUserId: uid,
      reason,
      details,
      status: "open",
      createdAt: now,
      updatedAt: now,
    });
    if (message) {
      const original = ref.collection("moderation_evidence").doc("original");
      transaction.create(original, {
        content: {description: text(message.text, 2000)},
        capturedAt: now,
      });
    }
    return {duplicate: false};
  });
}

export const submitGriyoReport = onCall(options, async (call) => {
  const uid = requireUser(call);
  const data = record(call.data);
  const id = documentId(data.targetId);
  const reason = text(data.reason, 30);
  if (!reasons.includes(reason) || (data.details != null &&
      (typeof data.details !== "string" ||
        data.details.trim().length > 1000))) {
    throw new HttpsError("invalid-argument", "Choose a valid report reason.");
  }
  const details = text(data.details);
  if ((reason === "other" ||
      (data.kind === "chat" && data.messageId == null)) && !details) {
    throw new HttpsError("invalid-argument", "Describe what happened.");
  }

  if (data.kind === "chat") {
    return submitChatReport(uid, id, data.messageId, reason, details);
  }

  const kind = targetKind(data.kind);
  const db = getFirestore();
  const {live} = targetRefs(kind, id);
  const reportId = createHash("sha256")
    .update(JSON.stringify([uid, kind, id])).digest("hex");
  const ref = db.collection("reports").doc(reportId);

  return db.runTransaction(async (transaction) => {
    const existing = await transaction.get(ref);
    if (existing.exists) return {duplicate: true};

    const snapshot = await transaction.get(live);
    const target = snapshot.data();
    if (!target ||
        (kind === "user_profile" && target.isProfilePublic !== true) ||
        (kind === "service_provider" && target.enabled !== true)) {
      throw new HttpsError("not-found", "This content is unavailable.");
    }
    const owner = targets[kind].post ? text(target[targets[kind].owner]) : id;
    if (!owner || owner === uid) {
      throw new HttpsError(
        "failed-precondition", "Cannot report this content.",
      );
    }

    const now = FieldValue.serverTimestamp();
    const captured = evidence(kind, target);
    transaction.create(ref, {
      ...(targets[kind].post ? {postType: kind, postId: id} : {}),
      targetType: kind,
      targetId: id,
      targetTitle: captured.title,
      reportedUserId: owner,
      reporterUserId: uid,
      reason,
      details,
      status: "open",
      createdAt: now,
      updatedAt: now,
    });
    const original = ref.collection("moderation_evidence").doc("original");
    transaction.create(original, {
      content: captured,
      version: version(kind, target),
      capturedAt: now,
    });
    return {duplicate: false};
  });
});

export const inspectGriyoReport = onCall(options, async (call) => {
  await requireModerator(call);
  const db = getFirestore();
  const id = documentId(record(call.data).reportId);
  const ref = db.collection("reports").doc(id);
  const report = (await ref.get()).data();
  if (!report) throw new HttpsError("not-found", "Report is unavailable.");

  let live = false;
  let archived = false;
  let supportsRemoval = false;
  let current = null;
  let targetVersion = "";
  try {
    const target = report.targetType === "chat" ? null : reportTarget(report);
    if (target) {
      const refs = targetRefs(target.kind, target.id);
      const [publicDoc, archivedDoc] = await db.getAll(refs.live, refs.archive);
      const data = publicDoc.data() ?? archivedDoc.data();
      current = data ? evidence(target.kind, data) : null;
      live = publicDoc.exists;
      archived = archivedDoc.exists;
      targetVersion = data ? version(target.kind, data) : "";
      supportsRemoval = targets[target.kind].post;
    }
  } catch (error) {
    // Historical reports can contain an invalid or missing target.
    if (!(error instanceof HttpsError)) throw error;
  }
  const [original, lastDecision] = await Promise.all([
    ref.collection("moderation_evidence").doc("original").get(),
    ref.collection("moderation_events").orderBy("createdAt", "desc")
      .limit(1).get(),
  ]);
  const captured = original.get("content") ?? null;
  return {
    current,
    original: captured && original.get("version") !== targetVersion ?
      captured : null,
    live,
    archived,
    supportsRemoval,
    targetVersion,
    lastNote: text(lastDecision.docs[0]?.get("note")),
  };
});

export const reviewGriyoReport = onCall(options, async (call) => {
  const moderator = await requireModerator(call);
  const data = record(call.data);
  const id = documentId(data.reportId);
  const action = text(data.action, 30);
  const note = text(data.note);
  if (!["needs_review", "dismissed", "removed", "restored"].includes(action) ||
      (data.note != null &&
        (typeof data.note !== "string" || data.note.trim().length > 1000)) ||
      (["removed", "restored"].includes(action) && !note)) {
    throw new HttpsError("invalid-argument", "A valid decision is required.");
  }

  const db = getFirestore();
  const ref = db.collection("reports").doc(id);
  await db.runTransaction(async (transaction) => {
    const report = (await transaction.get(ref)).data();
    if (!report) throw new HttpsError("not-found", "Report is unavailable.");
    const status = text(report.status);
    if (status !== data.expectedStatus ||
        (action === "restored" ? status !== "removed" :
          !["open", "needs_review"].includes(status)) ||
        status === action) {
      throw new HttpsError("failed-precondition", "Report status changed.");
    }

    if (action === "removed" || action === "restored") {
      const {kind, id: targetId} = reportTarget(report);
      if (!targets[kind].post) {
        throw new HttpsError(
          "failed-precondition", "This target is a profile.",
        );
      }
      const {live, archive} = targetRefs(kind, targetId);
      const [visible, archived] = await transaction.getAll(live, archive);
      const from = action === "removed" ? visible : archived;
      const to = action === "removed" ? archived : visible;
      const content = from.data();
      if (!content || to.exists ||
          version(kind, content) !== data.targetVersion ||
          content[targets[kind].owner] !== report.reportedUserId) {
        throw new HttpsError(
          "failed-precondition", "Post changed or is unavailable.",
        );
      }
      transaction.create(to.ref, content);
      transaction.delete(from.ref);
    }

    const now = FieldValue.serverTimestamp();
    transaction.update(ref, {status: action, updatedAt: now});
    transaction.create(ref.collection("moderation_events").doc(), {
      actorId: moderator,
      from: status,
      to: action,
      note,
      createdAt: now,
    });
  });
  return {ok: true};
});
