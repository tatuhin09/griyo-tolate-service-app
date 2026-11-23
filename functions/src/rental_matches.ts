import {createHash} from "node:crypto";
import {
  DocumentReference,
  FieldPath,
  FieldValue,
  getFirestore,
  QueryDocumentSnapshot,
} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";

const REGION = "asia-south1";
const PAGE_SIZE = 150;
const MATCH_RADIUS_KM = 2;
const INBOX = "rental_match_notifications";
const DEVICES = "rental_push_devices";

type Data = Record<string, unknown>;
type Point = {latitude: number; longitude: number};
type Match = {
  ownerId: string;
  seekerId: string;
  rent: number;
  bedrooms: number | null;
};

const map = (value: unknown): Data =>
  value && typeof value === "object" && !Array.isArray(value) ?
    value as Data : {};

const text = (value: unknown) =>
  typeof value === "string" ? value.trim() : "";

const digits = (value: string) => value.replace(
  /[০-৯]/g, (digit) => String(digit.charCodeAt(0) - "০".charCodeAt(0)),
);

const normalize = (value: unknown) => digits(text(value).toLowerCase())
  .normalize("NFC")
  .replace(/[\u200c\u200d]/g, "")
  .replace(/[^\p{L}\p{M}\p{N}]+/gu, " ")
  .trim();

const phrase = (value: string, match: string) =>
  ` ${value} `.includes(` ${match} `);

const amount = (value: unknown): number | null => {
  const cleaned = digits(text(value))
    .replace(/^(?:bdt|tk)\.?\s*|\s*(?:bdt|tk\.?|টাকা)$/gi, "")
    .replace(/[৳,\s]/g, "");
  const candidate = typeof value === "number" ? value :
    /^\d+(?:\.\d+)?$/.test(cleaned) ? Number(cleaned) : NaN;
  return Number.isFinite(candidate) && candidate >= 0 ? candidate : null;
};

const roomCount = (value: unknown) => {
  const number = amount(value);
  return number !== null && Number.isInteger(number) && number > 0 ?
    number : null;
};

const coordinate = (value: unknown): number | null => {
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value !== "string" || !value.trim()) return null;
  const point = Number(value);
  return Number.isFinite(point) ? point : null;
};

const pointFrom = (source: Data): Point | null => {
  const latitude = coordinate(source.latitude ?? source.lat);
  const longitude = coordinate(source.longitude ?? source.lng);
  return latitude !== null && longitude !== null &&
    Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180 ?
    {latitude, longitude} : null;
};

const rentalPoint = (rental: Data): Point | null => {
  const location = map(rental.location);
  for (const data of [location, map(location.geoPoint),
    map(rental.geoLocation), rental]) {
    const point = pointFrom(data);
    if (point) return point;
  }
  return null;
};

const requestedPoint = (request: Data): Point | null => {
  const {latE2, lngE2} = map(request.matchLocation);
  if (typeof latE2 !== "number" || typeof lngE2 !== "number" ||
      !Number.isInteger(latE2) || !Number.isInteger(lngE2)) return null;
  return pointFrom({latitude: latE2 / 100, longitude: lngE2 / 100});
};

const distanceKm = (a: Point, b: Point) => {
  const radians = (deg: number) => deg * Math.PI / 180;
  const dLat = radians(b.latitude - a.latitude);
  const dLng = radians(b.longitude - a.longitude);
  const h = Math.sin(dLat / 2) ** 2 +
    Math.cos(radians(a.latitude)) * Math.cos(radians(b.latitude)) *
    Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.sqrt(Math.min(1, h)));
};

const areaAliases = [
  ["mirpur", "mir pur", "মিরপুর", "মীরপুর"],
  ["dhanmondi", "dhanmandi", "ধানমন্ডি", "ধানমণ্ডি"],
  ["uttara", "uttra", "উত্তরা"],
  ["gulshan", "গুলশান"],
  ["banani", "বনানী", "বনানি"],
  ["baridhara", "বারিধারা"],
  ["badda", "বাড্ডা"],
  ["bashundhara", "basundhara", "bashundora", "বসুন্ধরা"],
  ["banasree", "banasri", "বনশ্রী"],
  ["rampura", "রামপুরা"],
  ["mohammadpur", "mohammedpur", "মোহাম্মদপুর", "মুহাম্মদপুর"],
  ["lalmatia", "লালমাটিয়া"],
  ["shyamoli", "shamoli", "শ্যামলী"],
  ["agargaon", "আগারগাঁও"],
  ["tejgaon", "তেজগাঁও"],
  ["pallabi", "পল্লবী"],
  ["kalshi", "কালশী", "কালশি"],
  ["shewrapara", "শেওড়াপাড়া", "sheorapara"],
  ["mohakhali", "মহাখালী"],
  ["khilkhet", "খিলক্ষেত"],
  ["malibagh", "malibag", "মালিবাগ"],
  ["moghbazar", "mogbazar", "মগবাজার"],
  ["jatrabari", "যাত্রাবাড়ী"],
  ["savar", "সাভার"],
  ["agrabad", "আগ্রাবাদ"],
  ["panchlaish", "পাঁচলাইশ", "পাঁচলাইস"],
  ["halishahar", "হালিশহর"],
  ["kotwali", "কোতোয়ালি"],
].map((group) => group.map(normalize));

const broadPlaces = new Set([
  "dhaka", "ঢাকা", "bangladesh", "বাংলাদেশ", "chattogram", "chittagong",
  "চট্টগ্রাম", "sylhet", "সিলেট", "rajshahi", "রাজশাহী", "khulna", "খুলনা",
  "barishal", "বরিশাল", "rangpur", "রংপুর", "mymensingh", "ময়মনসিংহ",
  "gazipur", "গাজীপুর", "narayanganj", "নারায়ণগঞ্জ", "cumilla", "কুমিল্লা",
].map(normalize));

const getAreas = (value: unknown): Set<string> => {
  const address = normalize(value);
  const recognized = areaAliases
    .filter((group) => group.some((alias) => phrase(address, alias)))
    .map((group) => group[0]);

  const specific = text(value).split(/[,،;\n]/).map(normalize)
    .filter((part) => part.length >= 3 && !broadPlaces.has(part) &&
      !/(^| )(road|street|house|building|রোড|বাসা|বাড়ি|সড়ক|গ্রাম)($| )/
        .test(part) && !/^\d+$/.test(part));
  return new Set([...recognized, ...specific]);
};

const sameArea = (rental: Data, request: Data) => {
  const a = rentalPoint(rental);
  const b = requestedPoint(request);
  if (a && b) return distanceKm(a, b) <= MATCH_RADIUS_KM;

  const location = map(rental.location);
  const rentalAreas = new Set([
    ...getAreas(location.area),
    ...getAreas(rental.area),
    ...getAreas(location.displayAddress ?? location.address ??
      rental.address ?? rental.location),
  ]);
  return [...getAreas(request.location)].some((area) => rentalAreas.has(area));
};

const propertyType = (value: unknown) => {
  const category = normalize(value);
  const groups: [string, string[]][] = [
    ["room", ["room", "roommate", "sublet", "hostel", "mess", "paying guest",
      "রুম", "সাবলেট", "হোস্টেল", "মেস"]],
    ["flat", ["flat", "apartment", "ফ্ল্যাট", "অ্যাপার্টমেন্ট"]],
    ["house", ["house", "villa", "duplex", "বাড়ি", "ভিলা", "ডুপ্লেক্স"]],
  ];
  return groups.find(([, types]) =>
    types.some((name) => phrase(category, normalize(name))))?.[0] ?? category;
};

const preferredTenant = (value: unknown) => {
  const normalized = normalize(value);
  if (["any", "anyone", "যে কেউ", "সবার জন্য"].some(
    (name) => normalized === normalize(name),
  )) return "";
  const groups: [string, string[]][] = [
    ["family", ["family", "ফ্যামিলি", "পরিবার"]],
    ["bachelor", ["bachelor", "student", "students", "ব্যাচেলর", "শিক্ষার্থী"]],
    ["couple", ["couple", "দম্পতি"]],
  ];
  return groups.find(([, aliases]) =>
    aliases.some((name) => phrase(normalized, normalize(name))))?.[0] ??
    normalized;
};

const isActive = (post: Data) =>
  ["", "active", "published", "available"].includes(normalize(post.status));

const matchPair = (rental: Data, request: Data): Match | null => {
  const ownerId = text(rental.ownerId);
  const seekerId = text(request.userId);
  if (!ownerId || !seekerId || ownerId === seekerId ||
    ownerId.includes("/") || seekerId.includes("/") ||
    !isActive(rental) || !isActive(request) ||
    rental.isAvailable === false ||
    map(rental.availability).isUnavailable === true) return null;

  const details = map(rental.propertyDetails);
  const rentType = propertyType(details.propertyType ??
    rental.propertyType ?? rental.category);
  const neededType = propertyType(request.propertyType ?? request.lookingFor);
  if (!rentType || (neededType && neededType !== rentType)) return null;

  const rentTenant = preferredTenant(details.preferredTenant ??
    rental.preferredTenant ?? rental.audience);
  const needTenant = preferredTenant(request.preferredTenant);
  if (rentTenant && needTenant && rentTenant !== needTenant) return null;

  const bedrooms = roomCount(details.bedrooms ?? rental.bedrooms);
  const requestedBeds = roomCount(request.bedrooms);
  if (requestedBeds !== null && (bedrooms ?? 0) < requestedBeds) return null;

  const rent = amount(rental.rent ?? rental.price ?? map(rental.pricing).price);
  const period = normalize(rental.rentPeriod ?? map(rental.pricing).period);
  if (rent === null || !["", "monthly", "month", "per month", "মাসিক", "মাস"]
    .map(normalize).includes(period)) return null;
  const min = amount(request.minBudget);
  const max = amount(request.maxBudget);
  if ((min !== null && rent < min) || (max !== null && rent > max)) return null;

  return sameArea(rental, request) ? {ownerId, seekerId, rent, bedrooms} : null;
};

const preferenceRef = (uid: string) =>
  getFirestore().collection("user_preferences").doc(uid);

const writeMatch = async (
  rentalRef: DocumentReference,
  requestRef: DocumentReference,
) => {
  const db = getFirestore();
  const id = createHash("sha256").update(JSON.stringify([
    rentalRef.id, requestRef.id,
  ])).digest("hex");
  await db.runTransaction(async (transaction) => {
    const [rental, request] = await transaction.getAll(rentalRef, requestRef);
    if (!rental.exists || !request.exists) return;
    const match = matchPair(map(rental.data()), map(request.data()));
    if (!match) return;

    const owner = db.collection("users").doc(match.ownerId)
      .collection(INBOX).doc(id);
    const seeker = db.collection("users").doc(match.seekerId)
      .collection(INBOX).doc(id);
    const [ownerNote, seekerNote, ownerPrefs, seekerPrefs] =
      await transaction.getAll(owner, seeker,
        preferenceRef(match.ownerId), preferenceRef(match.seekerId));
    const common = {
      listingId: rentalRef.id,
      requestId: requestRef.id,
      rent: match.rent,
      bedrooms: match.bedrooms,
      createdAt: FieldValue.serverTimestamp(),
      readAt: null,
    };
    if (!ownerNote.exists && ownerPrefs.data()?.recommendations !== false) {
      transaction.create(owner, {...common, kind: "matching_home_request"});
    }
    if (!seekerNote.exists && seekerPrefs.data()?.recommendations !== false) {
      transaction.create(seeker, {...common, kind: "matching_rental"});
    }
  });
};

const matchAgainstExisting = async (
  incoming: QueryDocumentSnapshot,
  kind: "rental" | "request",
) => {
  const latest = await incoming.ref.get();
  const newPost = map(latest.data());
  if (!latest.exists || !isActive(newPost)) return;

  const otherCollection = kind === "rental" ? "looking_for_posts" : "posts";
  const query = getFirestore().collection(otherCollection)
    .orderBy(FieldPath.documentId()).limit(PAGE_SIZE);
  let page = await query.get();

  while (!page.empty) {
    const candidates = page.docs.filter((candidate) => {
      const other = map(candidate.data());
      return kind === "rental" ?
        matchPair(newPost, other) !== null : matchPair(other, newPost) !== null;
    });
    for (let index = 0; index < candidates.length; index += 8) {
      await Promise.all(candidates.slice(index, index + 8).map((candidate) =>
        kind === "rental" ?
          writeMatch(incoming.ref, candidate.ref) :
          writeMatch(candidate.ref, incoming.ref),
      ));
    }

    if (page.size < PAGE_SIZE) break;
    page = await query.startAfter(page.docs[page.docs.length - 1]).get();
  }
};

export const matchNewRentalListing = onDocumentCreated(
  {document: "posts/{postId}", region: REGION, retry: true,
    timeoutSeconds: 300},
  async (event) => {
    if (event.data) await matchAgainstExisting(event.data, "rental");
  },
);

export const matchNewHomeRequest = onDocumentCreated(
  {document: "looking_for_posts/{requestId}", region: REGION, retry: true,
    timeoutSeconds: 300},
  async (event) => {
    if (event.data) await matchAgainstExisting(event.data, "request");
  },
);

const pushCopy = (data: Data, english: boolean) => {
  const owner = data.kind === "matching_home_request";
  const format = new Intl.NumberFormat(english ? "en-BD" : "bn-BD");
  const rent = format.format(amount(data.rent) ?? 0);
  const beds = roomCount(data.bedrooms);
  const rooms = beds === null ? "" :
    english ? ` · ${format.format(beds)} bedrooms` :
      ` · ${format.format(beds)} বেডরুম`;
  if (english) {
    return {
      title: owner ? "Someone nearby is looking for a home" :
        "A rental matches your home request",
      body: owner ?
        "Your listing matches their area and needs. View their request." :
        `New rental at ৳${rent}/month${rooms}. See the listing in Griyo.`,
    };
  }

  return {
    title: owner ? "কাছাকাছি একজন বাসা খুঁজছেন" :
      "আপনার চাহিদার সঙ্গে একটি বাসা মিলেছে",
    body: owner ?
      "এলাকা ও চাহিদা আপনার পোস্টের সঙ্গে মিলে। Griyo-তে তাঁর চাহিদা দেখুন।" :
      `মাসে ৳${rent}${rooms}। Griyo-তে নতুন ভাড়ার পোস্টটি দেখুন।`,
  };
};

export const sendRentalMatchPush = onDocumentCreated(
  {document: `users/{uid}/${INBOX}/{notificationId}`, region: REGION},
  async (event) => {
    const data = map(event.data?.data());
    if (!["matching_home_request", "matching_rental"]
      .includes(text(data.kind))) return;
    const uid = event.params.uid;
    if ((await preferenceRef(uid).get()).data()?.recommendations === false) {
      return;
    }

    const devices = await getFirestore().collection("users").doc(uid)
      .collection(DEVICES).orderBy("updatedAt", "desc").limit(20).get();
    const registrations = new Map<string, QueryDocumentSnapshot>();
    for (const device of devices.docs) {
      const token = text(device.get("token"));
      if (token && !registrations.has(token)) registrations.set(token, device);
    }

    await Promise.all([...registrations].map(async ([token, device]) => {
      try {
        await getMessaging().send({
          token,
          notification: pushCopy(data, device.get("language") === "en"),
          data: {
            type: "rental_match",
            notificationId: event.params.notificationId,
            recipientId: uid,
          },
          android: {notification: {tag: event.params.notificationId}},
          apns: {headers: {"apns-collapse-id": event.params.notificationId}},
        });
      } catch (error) {
        const code = (error as {code?: string}).code;
        if (code === "messaging/registration-token-not-registered" ||
            code === "messaging/invalid-registration-token") {
          await getFirestore().runTransaction(async (transaction) => {
            const current = await transaction.get(device.ref);
            if (current.data()?.token === token) transaction.delete(device.ref);
          });
        } else {
          logger.warn("Rental match push delivery failed", {code});
        }
      }
    }));
  },
);
