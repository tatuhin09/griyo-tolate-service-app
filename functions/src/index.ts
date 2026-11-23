import {initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {
  FieldValue,
  getFirestore,
  Timestamp,
  Transaction,
} from "firebase-admin/firestore";
import {
  CallableRequest,
  HttpsError,
  onCall,
} from "firebase-functions/v2/https";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";

initializeApp();

const db = getFirestore();
const REGION = "asia-south1";
const MATCH_BATCH_SIZE = 10;
const MATCH_POST_SCAN_LIMIT = 200;

type DataMap = Record<string, unknown>;

type MatchCandidate = {
  providerId: string;
  score: number;
  tieBreaker: number;
};

type MatchResult = {
  providerIds: string[];
  candidateCount: number;
  scannedPostCount: number;
};

/**
 * Converts an unknown value to a plain map when possible.
 *
 * @param {unknown} value Value to normalize.
 * @return {DataMap} A safe plain object map.
 */
function asMap(value: unknown): DataMap {
  if (
    value !== null &&
    typeof value === "object" &&
    !Array.isArray(value)
  ) {
    return value as DataMap;
  }

  return {};
}

/**
 * Converts an unknown value to trimmed text.
 *
 * @param {unknown} value Value to normalize.
 * @return {string} Trimmed text or an empty string.
 */
function text(value: unknown): string {
  return value?.toString().trim() ?? "";
}

/**
 * Converts an unknown value to a finite number.
 *
 * @param {unknown} value Value to normalize.
 * @return {number} A finite number, or zero.
 */
function numberValue(value: unknown): number {
  if (typeof value === "number") {
    return Number.isFinite(value) ? value : 0;
  }

  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : 0;
}

/**
 * Converts a value to a two-decimal monetary amount.
 *
 * @param {unknown} value Value to normalize.
 * @return {number} Rounded monetary amount.
 */
function money(value: unknown): number {
  return Math.round(
    (numberValue(value) + Number.EPSILON) * 100,
  ) / 100;
}

/**
 * Requires an authenticated Firebase user id.
 *
 * @param {string | undefined} uid Callable authentication uid.
 * @return {string} Authenticated uid.
 */
function requireUid(uid: string | undefined): string {
  if (!uid) {
    throw new HttpsError(
      "unauthenticated",
      "Please sign in to continue.",
    );
  }

  return uid;
}

/**
 * Extracts and validates a service request id from callable data.
 *
 * @param {unknown} data Callable request payload.
 * @return {string} Validated request id.
 */
function requireRequestId(data: unknown): string {
  const requestId = text(asMap(data).requestId);

  if (!requestId || requestId.includes("/") || requestId.length > 1500 ||
      requestId === "." || requestId === "..") {
    throw new HttpsError(
      "invalid-argument",
      "requestId is required.",
    );
  }

  return requestId;
}

/**
 * Normalizes user-entered text for matching.
 *
 * @param {unknown} value Source value.
 * @return {string} Lowercase searchable text.
 */
function normalized(value: unknown): string {
  return text(value)
    .toLowerCase()
    .replace(/[\u2019']/g, "")
    .replace(/[^a-z0-9\u0980-\u09ff]+/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

/**
 * Maps customer service ids and provider labels to one matching key.
 *
 * @param {unknown} value Category id or label.
 * @return {string} Canonical service key.
 */
function canonicalServiceKey(value: unknown): string {
  const key = normalized(value).replace(/\s+/g, "_");
  const aliases: Record<string, string> = {
    ac_repair: "ac_repair",
    ac_service: "ac_repair",
    air_conditioner: "ac_repair",
    plumbing: "plumbing",
    plumber: "plumbing",
    electrical: "electrical",
    electrician: "electrical",
    painting: "painting",
    painter: "painting",
    home_repair: "home_repair",
    carpenter: "home_repair",
    handyman: "home_repair",
    cleaning: "cleaning",
    cleaner: "cleaning",
    appliance: "appliance_repair",
    appliance_repair: "appliance_repair",
    pest_control: "pest_control",
    shifting: "moving",
    moving: "moving",
    salon: "salon",
    cooking: "cooking",
  };

  return aliases[key] ?? key;
}

/**
 * Returns provider-post category labels used by the current Flutter form.
 *
 * @param {string} key Canonical customer service key.
 * @param {unknown} fallbackTitle Customer category title.
 * @return {string[]} Query-safe provider category labels.
 */
function providerCategoryLabels(
  key: string,
  fallbackTitle: unknown,
): string[] {
  const labelsByKey: Record<string, string[]> = {
    ac_repair: ["AC Service"],
    plumbing: ["Plumber"],
    electrical: ["Electrician"],
    painting: ["Painting"],
    home_repair: ["Carpenter", "Security", "Other"],
    cleaning: ["Cleaning"],
    appliance_repair: ["Appliance Repair"],
    pest_control: ["Pest Control"],
    moving: ["Moving"],
    salon: ["Other"],
    cooking: ["Other"],
  };

  const configured = labelsByKey[key];

  if (configured && configured.length > 0) {
    return configured;
  }

  const fallback = text(fallbackTitle);
  return fallback ? [fallback] : ["Other"];
}

/**
 * Checks whether an "Other" provider post actually fits the request.
 *
 * @param {string} key Canonical service key.
 * @param {DataMap} post Provider service post.
 * @return {boolean} Whether the post content is relevant.
 */
function otherPostIsRelevant(
  key: string,
  post: DataMap,
): boolean {
  if (text(post.category) !== "Other") {
    return true;
  }

  const searchable = normalized(
    `${text(post.title)} ${text(post.description)}`,
  );
  const keywordsByKey: Record<string, string[]> = {
    home_repair: ["repair", "handyman", "maintenance", "home"],
    salon: ["salon", "barber", "beauty", "hair", "makeup"],
    cooking: ["cook", "cooking", "chef", "catering", "food"],
  };
  const keywords = keywordsByKey[key] ?? [key.replace(/_/g, " ")];

  return keywords.some((keyword) => searchable.includes(keyword));
}

/**
 * Adds a broad city token for common Dhaka neighbourhoods.
 *
 * @param {Set<string>} tokens Parsed area tokens.
 * @return {Set<string>} Tokens with useful city aliases.
 */
function addCityAliases(tokens: Set<string>): Set<string> {
  const dhakaAreas = new Set([
    "banani",
    "badda",
    "bashundhara",
    "dhanmondi",
    "gulshan",
    "jatrabari",
    "khilgaon",
    "mirpur",
    "mohakhali",
    "mohammadpur",
    "motijheel",
    "rampura",
    "tejgaon",
    "uttara",
    "wari",
  ]);

  if ([...tokens].some((token) => dhakaAreas.has(token))) {
    tokens.add("dhaka");
  }

  return tokens;
}

/**
 * Creates significant location tokens from a free-text service area.
 *
 * @param {unknown} value Area text.
 * @return {Set<string>} Comparable location tokens.
 */
function locationTokens(value: unknown): Set<string> {
  const ignored = new Set([
    "all",
    "and",
    "area",
    "at",
    "bangladesh",
    "bd",
    "city",
    "coverage",
    "district",
    "in",
    "near",
    "nearby",
    "service",
    "services",
    "the",
    "এলাকা",
    "সব",
    "সমগ্র",
    "সার্ভিস",
    "সেবা",
  ]);
  const tokens = normalized(value)
    .split(" ")
    .filter((token) => token.length > 1 && !ignored.has(token));

  return addCityAliases(new Set(tokens));
}

/**
 * Scores how well a provider coverage area fits the customer area.
 *
 * @param {unknown} needArea Customer area.
 * @param {unknown} providerArea Provider coverage area.
 * @return {number} Zero when unmatched; otherwise a positive score.
 */
function serviceAreaScore(
  needArea: unknown,
  providerArea: unknown,
): number {
  const need = normalized(needArea);
  const provider = normalized(providerArea);

  if (!need || !provider) {
    return 0;
  }

  if (need === provider) {
    return 70;
  }

  if (
    (need.length >= 3 && provider.includes(need)) ||
    (provider.length >= 3 && need.includes(provider))
  ) {
    return 60;
  }

  const needTokens = locationTokens(need);
  const providerTokens = locationTokens(provider);
  let shared = 0;

  for (const token of needTokens) {
    if (providerTokens.has(token)) {
      shared += 1;
    }
  }

  if (shared >= 2) {
    return 55;
  }

  return shared === 1 ? 35 : 0;
}

/**
 * Checks the current self-service Provider Mode fields.
 *
 * @param {DataMap} profile Provider user document.
 * @return {boolean} Whether matching may include this account.
 */
function providerProfileIsEnabled(profile: DataMap): boolean {
  const accountStatus = text(profile.status);

  if (accountStatus && accountStatus !== "active") {
    return false;
  }

  const roles = Array.isArray(profile.roles) ? profile.roles : [];
  const serviceProvider = asMap(profile.serviceProvider);

  if (typeof profile.providerModeEnabled === "boolean") {
    return profile.providerModeEnabled;
  }
  if (typeof serviceProvider.enabled === "boolean") {
    return serviceProvider.enabled;
  }
  return roles.some((role) => text(role) === "service_provider");
}

/**
 * Returns a deterministic number used to distribute equal-score jobs.
 *
 * @param {string} value Need/provider pair.
 * @return {number} Unsigned stable hash.
 */
function stableHash(value: string): number {
  let hash = 2166136261;

  for (let index = 0; index < value.length; index += 1) {
    hash ^= value.charCodeAt(index);
    hash = Math.imul(hash, 16777619);
  }

  return hash >>> 0;
}

/**
 * Finds active provider accounts that match category and service area.
 *
 * @param {string} needId Service-need document id.
 * @param {DataMap} need Service-need data.
 * @return {Promise<MatchResult>} Ranked provider ids and diagnostics.
 */
async function findServiceNeedMatches(
  needId: string,
  need: DataMap,
): Promise<MatchResult> {
  const categoryKey = canonicalServiceKey(
    text(need.categoryId) || need.categoryTitle,
  );
  const categoryLabels = providerCategoryLabels(
    categoryKey,
    need.categoryTitle,
  );
  const customerId = text(need.customerId);
  const urgent = need.urgent === true;
  const postsSnapshot = await db
    .collection("service_posts")
    .where("category", "in", categoryLabels)
    .limit(MATCH_POST_SCAN_LIMIT)
    .get();
  const bestPostByProvider = new Map<
    string,
    {post: DataMap; baseScore: number}
  >();

  for (const document of postsSnapshot.docs) {
    const post = document.data() as DataMap;
    const providerId = text(post.providerId);

    if (
      !providerId ||
      providerId === customerId ||
      text(post.status) !== "active" ||
      !otherPostIsRelevant(categoryKey, post)
    ) {
      continue;
    }

    const areaScore = serviceAreaScore(
      need.area,
      post.serviceArea,
    );

    if (areaScore <= 0) {
      continue;
    }

    const availability = asMap(post.availability);
    const emergencyBonus = urgent &&
        availability.emergencyService === true ? 12 : 0;
    const baseScore = 100 + areaScore + emergencyBonus;
    const existing = bestPostByProvider.get(providerId);

    if (!existing || baseScore > existing.baseScore) {
      bestPostByProvider.set(providerId, {
        post,
        baseScore,
      });
    }
  }

  const providerEntries = [...bestPostByProvider.entries()];

  if (providerEntries.length === 0) {
    return {
      providerIds: [],
      candidateCount: 0,
      scannedPostCount: postsSnapshot.size,
    };
  }

  const accountRefs = providerEntries.map(([providerId]) =>
    db.collection("users").doc(providerId),
  );
  const publicProfileRefs = providerEntries.map(([providerId]) =>
    db.collection("provider_profiles").doc(providerId),
  );
  const snapshots = await db.getAll(...accountRefs, ...publicProfileRefs);
  const candidates: MatchCandidate[] = [];

  for (let index = 0; index < providerEntries.length; index += 1) {
    const [providerId, providerEntry] = providerEntries[index];
    const profileSnapshot = snapshots[index];
    const publicProfile = snapshots[index + accountRefs.length].data();
    if (publicProfile?.enabled !== true ||
        publicProfile.profileStatus === "draft") {
      continue;
    }

    if (!profileSnapshot.exists) {
      continue;
    }

    const profile = profileSnapshot.data() as DataMap;

    if (!providerProfileIsEnabled(profile)) {
      continue;
    }

    const rating = Math.max(
      0,
      Math.min(
        5,
        numberValue(
          profile.rating ??
          profile.averageRating ??
          providerEntry.post.rating,
        ),
      ),
    );
    const verified = profile.verified === true ||
      profile.providerVerified === true ||
      profile.identityVerified === true;
    const score = providerEntry.baseScore +
      rating * 2 +
      (verified ? 8 : 0);

    candidates.push({
      providerId,
      score,
      tieBreaker: stableHash(`${needId}:${providerId}`),
    });
  }

  candidates.sort((first, second) => {
    if (second.score !== first.score) {
      return second.score - first.score;
    }

    return first.tieBreaker - second.tieBreaker;
  });

  const matching = asMap(need.matching);
  const requestedBatch = Math.trunc(
    numberValue(matching.batchSize),
  );
  const batchSize = Math.min(
    MATCH_BATCH_SIZE,
    Math.max(1, requestedBatch || MATCH_BATCH_SIZE),
  );

  return {
    providerIds: candidates
      .slice(0, batchSize)
      .map((candidate) => candidate.providerId),
    candidateCount: candidates.length,
    scannedPostCount: postsSnapshot.size,
  };
}

/**
 * Matches a newly created marketplace service need to active providers.
 */
export const matchServiceNeedProviders = onDocumentCreated(
  {
    document: "service_need_posts/{needId}",
    region: REGION,
  },
  async (event) => {
    const snapshot = event.data;
    const needId = text(event.params.needId);

    if (!snapshot || !needId) {
      logger.warn("Service-need matcher received no document.");
      return;
    }

    const initialNeed = snapshot.data() as DataMap;

    if (
      text(initialNeed.requestMode) !== "marketplace" ||
      text(initialNeed.visibility) !== "matched_providers" ||
      text(initialNeed.status) !== "open"
    ) {
      logger.info("Service need does not require marketplace matching.", {
        needId,
      });
      return;
    }

    try {
      const result = await findServiceNeedMatches(
        needId,
        initialNeed,
      );

      await db.runTransaction(async (transaction) => {
        const latestSnapshot = await transaction.get(snapshot.ref);

        if (!latestSnapshot.exists) {
          return;
        }

        const latest = latestSnapshot.data() as DataMap;
        const matching = asMap(latest.matching);

        if (
          text(latest.status) !== "open" ||
          text(latest.requestMode) !== "marketplace" ||
          text(matching.status) !== "pending"
        ) {
          return;
        }

        transaction.update(snapshot.ref, {
          "matchedProviderIds": result.providerIds,
          "matching.status": result.providerIds.length > 0 ?
            "matched" : "no_match",
          "matching.matchedProviderCount":
            result.providerIds.length,
          "matching.candidateCount": result.candidateCount,
          "matching.scannedPostCount": result.scannedPostCount,
          "matching.notifiedProviderCount": 0,
          "matching.algorithmVersion": 1,
          "matching.lastMatchedAt":
            FieldValue.serverTimestamp(),
          "updatedAt": FieldValue.serverTimestamp(),
        });
      });

      logger.info("Service-need provider matching completed.", {
        needId,
        matchedProviderCount: result.providerIds.length,
        candidateCount: result.candidateCount,
      });
    } catch (error) {
      logger.error("Service-need provider matching failed.", {
        needId,
        error,
      });

      await snapshot.ref.set(
        {
          "matching.status": "error",
          "matching.lastMatchedAt":
            FieldValue.serverTimestamp(),
          "updatedAt": FieldValue.serverTimestamp(),
        },
        {merge: true},
      );

      throw error;
    }
  },
);

const bookingSteps = {
  schedule: {
    actor: "provider",
    from: ["accepted"],
    to: "scheduled",
    event: "scheduled",
    note: "Service scheduled.",
  },
  finish: {
    actor: "provider",
    from: ["in_progress"],
    to: "completion_pending",
    event: "completion_pending",
    note: "Provider marked work as finished.",
  },
  complete: {
    actor: "customer",
    from: ["completion_pending"],
    to: "completed",
    event: "completed",
    note: "Customer confirmed service completion.",
  },
  cancel: {
    actor: "participant",
    from: ["pending", "accepted", "scheduled"],
    to: "cancelled",
    event: "cancelled",
    note: "Booking cancelled.",
  },
} as const;

type BookingAction = keyof typeof bookingSteps;

/**
 * Releases a historical hold once, in the same transaction as the booking.
 * An inconsistent old hold remains recorded for reconciliation.
 *
 * @param {Transaction} transaction Firestore transaction.
 * @param {string} requestId Booking document id.
 * @param {string} providerId Provider's user id.
 * @param {DataMap} financial Historical financial data.
 * @return {Promise<DataMap>} Booking fields to update.
 */
async function releaseLegacyHold(
  transaction: Transaction,
  requestId: string,
  providerId: string,
  financial: DataMap,
): Promise<DataMap> {
  if (financial.commissionStatus !== "reserved") return {};
  if (!providerId || providerId.includes("/")) {
    logger.warn("Historical fee hold needs a provider account", {requestId});
    return {};
  }

  const amount = money(financial.commissionAmount);
  const account = db.collection("provider_fee_accounts").doc(providerId);
  const ledger = account.collection("transactions").doc(requestId + "_release");
  const [balance, existingRelease] = await transaction.getAll(account, ledger);
  const data = balance.data() ?? {};
  const reserved = money(data.reservedBalance);
  const released = {
    "financial.commissionStatus": "released",
    "financial.releasedTransactionId": ledger.id,
    "financial.releasedAt": FieldValue.serverTimestamp(),
    "financial.updatedAt": FieldValue.serverTimestamp(),
  };

  if (existingRelease.exists) return released;
  if (!balance.exists || amount <= 0 || reserved < amount) {
    logger.warn("Historical fee hold needs reconciliation", {requestId});
    return {};
  }

  const availableBalance = money(numberValue(data.availableBalance) + amount);
  const reservedBalance = money(reserved - amount);
  transaction.update(account, {
    availableBalance,
    reservedBalance,
    lifetimeReleased: money(numberValue(data.lifetimeReleased) + amount),
    updatedAt: FieldValue.serverTimestamp(),
  });
  transaction.create(ledger, {
    transactionId: ledger.id,
    providerId,
    type: "commission_release",
    status: "posted",
    direction: "release",
    amount,
    currency: "BDT",
    requestId,
    availableBalanceAfter: availableBalance,
    reservedBalanceAfter: reservedBalance,
    note: "Historical hold released for free booking.",
    createdAt: FieldValue.serverTimestamp(),
  });

  return released;
}

/**
 * Applies a participant's action to a free booking.
 *
 * @param {CallableRequest} call Callable payload and authentication context.
 * @param {BookingAction} action Booking action validated by the caller.
 * @return {Promise<object>} Current booking state.
 */
async function updateBooking(call: CallableRequest, action: BookingAction) {
  const uid = requireUid(call.auth?.uid);
  const requestId = requireRequestId(call.data);
  const payload = asMap(call.data);
  const step = bookingSteps[action];
  const ref = db.collection("service_requests").doc(requestId);

  return db.runTransaction(async (transaction) => {
    const request = (await transaction.get(ref)).data();
    if (!request) throw new HttpsError("not-found", "Booking not found.");

    const providerId = text(request.providerId);
    const isProvider = uid === providerId;
    const isCustomer = uid === request.requesterId;
    if ((!isProvider && !isCustomer) ||
        (step.actor === "provider" && !isProvider) ||
        (step.actor === "customer" && !isCustomer)) {
      throw new HttpsError("permission-denied", "Action unavailable.");
    }

    const status = text(request.status);
    if (status === step.to) {
      return {ok: true, requestId, status, idempotent: true};
    }
    const allowed: readonly string[] = step.from;
    if (!allowed.includes(status)) {
      throw new HttpsError(
        "failed-precondition", "Booking status has changed.",
      );
    }

    const now = FieldValue.serverTimestamp();
    const updates: DataMap = {
      status: step.to,
      statusUpdatedAt: now,
      updatedAt: now,
    };
    let note: string = step.note;

    if (action === "schedule") {
      const time = payload.scheduledAt;
      const today = Date.now();
      const maxDate = today + 181 * 24 * 60 * 60 * 1000;
      if (typeof time !== "number" || !Number.isSafeInteger(time) ||
          time < today - 5 * 60 * 1000 || time > maxDate) {
        throw new HttpsError("invalid-argument", "Choose a future time.");
      }
      const scheduleNote = text(payload.note).slice(0, 1000);
      updates.schedule = {
        scheduledAt: Timestamp.fromMillis(time),
        note: scheduleNote,
        by: uid,
        updatedAt: now,
      };
      note = scheduleNote || note;
    } else if (action === "finish") {
      updates["completion.providerFinishedAt"] = now;
      updates["completion.providerFinishedBy"] = uid;
    } else if (action === "complete") {
      updates["completion.customerConfirmedAt"] = now;
      updates["completion.customerConfirmedBy"] = uid;
      updates.reviewEligible = true;
    } else {
      note = text(payload.reason).slice(0, 1000);
      if (!note) {
        throw new HttpsError("invalid-argument", "Enter a reason.");
      }
      updates.cancellation = {reason: note, by: uid, at: now};
    }

    const released = await releaseLegacyHold(
      transaction, requestId, providerId, asMap(request.financial),
    );
    transaction.update(ref, {...updates, ...released});
    transaction.create(ref.collection("timeline").doc(), {
      eventType: step.event,
      actorId: uid,
      fromStatus: status,
      toStatus: step.to,
      note,
      createdAt: now,
    });
    return {ok: true, requestId, status: step.to, idempotent: false};
  });
}

export const updateFreeServiceBooking = onCall({region: REGION}, (call) => {
  const action = text(asMap(call.data).action);
  if (action !== "schedule" && action !== "finish" &&
      action !== "complete" && action !== "cancel") {
    throw new HttpsError("invalid-argument", "Unknown booking action.");
  }
  return updateBooking(call, action);
});

// Keep deployed callable names safe for installed versions of the app.
export const providerFinishJob = onCall(
  {region: REGION}, (call) => updateBooking(call, "finish"),
);
export const confirmCompletionAndCharge = onCall(
  {region: REGION}, (call) => updateBooking(call, "complete"),
);
export const cancelRequestAndReleaseCommission = onCall(
  {region: REGION}, (call) => updateBooking(call, "cancel"),
);
export const acceptQuoteAndReserveCommission = onCall(
  {region: REGION}, (call) => {
    requireUid(call.auth?.uid);
    throw new HttpsError(
      "failed-precondition",
      "Bookings are now free. Update Griyo to continue.",
    );
  },
);

/**
 * Releases an old hold when the booking is already closed.
 */
export const releaseReservedCommission = onCall(
  {region: REGION}, async (call) => {
    const uid = requireUid(call.auth?.uid);
    const requestId = requireRequestId(call.data);
    const ref = db.collection("service_requests").doc(requestId);
    return db.runTransaction(async (transaction) => {
      const request = (await transaction.get(ref)).data();
      if (!request) throw new HttpsError("not-found", "Booking not found.");
      const providerId = text(request.providerId);
      if (uid !== request.requesterId && uid !== providerId) {
        throw new HttpsError("permission-denied", "Action unavailable.");
      }
      if (!["cancelled", "rejected", "completed"].includes(request.status)) {
        throw new HttpsError("failed-precondition", "Booking is still active.");
      }
      const updated = await releaseLegacyHold(
        transaction, requestId, providerId, asMap(request.financial),
      );
      if (Object.keys(updated).length > 0) transaction.update(ref, updated);
      return {ok: true, requestId, status: request.status};
    });
  },
);

export const bookServiceNeedOffer = onCall({region: REGION}, async (call) => {
  const uid = requireUid(call.auth?.uid);
  const payload = asMap(call.data);
  const needId = requireRequestId({requestId: payload.needId});
  const offerId = requireRequestId({requestId: payload.offerId});
  const needRef = db.collection("service_need_posts").doc(needId);
  const offers = db.collection("service_need_offers");
  const offerRef = offers.doc(offerId);
  const requestRef = db.collection("service_requests").doc();

  return db.runTransaction(async (transaction) => {
    const need = (await transaction.get(needRef)).data();
    if (!need || need.customerId !== uid) {
      throw new HttpsError("permission-denied", "Job unavailable.");
    }
    if (need.status === "booking" && need.selectedOfferId === offerId &&
        text(need.sourceDirectRequestId)) {
      return {requestId: need.sourceDirectRequestId};
    }
    if (!["open", "offer_limit_reached"].includes(need.status)) {
      throw new HttpsError("failed-precondition", "Job is no longer open.");
    }

    const offer = (await transaction.get(offerRef)).data();
    if (!offer || offer.serviceNeedId !== needId || offer.customerId !== uid ||
        offer.status !== "active") {
      throw new HttpsError("failed-precondition", "Offer is unavailable.");
    }

    const providerId = text(offer.providerId);
    const matches: unknown = need.matchedProviderIds;
    if (!providerId || providerId === uid ||
        !Array.isArray(matches) || !matches.includes(providerId)) {
      throw new HttpsError("failed-precondition", "Provider unavailable.");
    }
    const [account, profile] = await transaction.getAll(
      db.collection("users").doc(providerId),
      db.collection("provider_profiles").doc(providerId),
    );
    const provider = profile.data() ?? {};
    if (!providerProfileIsEnabled(account.data() ?? {}) ||
        provider.enabled !== true || provider.profileStatus === "draft") {
      throw new HttpsError("failed-precondition", "Provider is unavailable.");
    }
    const activeOffers = await transaction.get(
      offers.where("serviceNeedId", "==", needId),
    );

    const now = FieldValue.serverTimestamp();
    const schedule = asMap(need.schedule);
    const photos: unknown = need.imageUrls;
    const serviceImage = Array.isArray(photos) ? text(photos[0]) : "";
    transaction.create(requestRef, {
      requestId: requestRef.id,
      requesterId: uid,
      requesterName: text(need.customerName) || "Griyo Customer",
      requesterPhotoUrl: text(need.customerPhotoUrl) || null,
      requesterPhone: "",
      providerId,
      providerName: text(provider.providerName) || "Service Provider",
      providerPhotoUrl: text(provider.providerPhotoUrl) || null,
      providerPhone: "",
      servicePostId: null,
      serviceTitle: text(need.title) || "Home Service",
      serviceCategory: text(need.categoryTitle),
      serviceImage: serviceImage || null,
      location: text(need.area),
      details: text(need.description),
      budget: "",
      preferredDate: schedule.preferredDate ?? null,
      status: "accepted",
      statusUpdatedAt: now,
      quotation: {amount: null, status: "not_sent"},
      financial: {commissionStatus: "none"},
      schedule: {scheduledAt: null, note: ""},
      conversationId: null,
      payment: {status: "not_required", amount: null},
      review: {submitted: false, reviewId: null, submittedAt: null},
      createdAt: now,
      updatedAt: now,
    });
    transaction.create(requestRef.collection("timeline").doc(), {
      eventType: "accepted",
      actorId: uid,
      fromStatus: null,
      toStatus: "accepted",
      note: "Customer booked a provider who offered to help.",
      createdAt: now,
    });

    for (const candidate of activeOffers.docs) {
      if (candidate.get("status") !== "active") continue;
      const selected = candidate.id === offerId;
      transaction.update(candidate.ref, {
        status: selected ? "selected" : "not_selected",
        serviceRequestId: selected ? requestRef.id : null,
        updatedAt: now,
      });
    }
    transaction.update(needRef, {
      status: "booking",
      selectedProviderId: providerId,
      selectedOfferId: offerId,
      sourceDirectRequestId: requestRef.id,
      updatedAt: now,
    });
    return {requestId: requestRef.id};
  });
});

/**
 * Ensures the signed-in Firebase user carries Supabase's authenticated role.
 *
 * Existing custom claims are preserved. The caller can only update its own
 * Firebase user because the uid is taken from verified callable auth context.
 */
export const ensureSupabaseAuthenticatedRole = onCall(
  {region: REGION},
  async (request) => {
    const uid = requireUid(request.auth?.uid);
    const user = await getAuth().getUser(uid);
    if (user.disabled ||
        request.auth?.token.firebase.sign_in_provider === "anonymous") {
      throw new HttpsError("permission-denied", "Sign in to a Griyo account.");
    }
    const existingClaims = user.customClaims ?? {};

    if (existingClaims.role === "authenticated") {
      return {updated: false};
    }

    await getAuth().setCustomUserClaims(uid, {
      ...existingClaims,
      role: "authenticated",
    });

    return {updated: true};
  },
);


export {
  matchNewRentalListing,
  matchNewHomeRequest,
  sendRentalMatchPush,
} from "./rental_matches";

export {
  inspectGriyoReport,
  reviewGriyoReport,
  submitGriyoReport,
} from "./moderation";

export {sendChatMessagePush} from "./chat_push";
