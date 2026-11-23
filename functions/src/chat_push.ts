import {createHash} from "node:crypto";
import {getFirestore, QueryDocumentSnapshot} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";

export const sendChatMessagePush = onDocumentCreated({
  region: "asia-south1",
  document: "conversations/{conversationId}/messages/{messageId}",
}, async (event) => {
  const message = event.data;
  if (!message) return;
  const sender = message.get("senderId");
  if (typeof sender !== "string" || !sender) return;
  const db = getFirestore();
  const ref = message.ref.parent.parent;
  if (!ref) return;

  const chat = (await ref.get()).data();
  const participants: unknown = chat?.participants;
  if (!chat || !Array.isArray(participants) || participants.length !== 2 ||
      !participants.includes(sender)) return;
  const recipient = participants.find((participant) => participant !== sender);
  if (typeof recipient !== "string" || !recipient || recipient.includes("/") ||
      sender.includes("/") || chat.blockedBy?.[sender] === true ||
      chat.blockedBy?.[recipient] === true ||
      Number(chat.unreadCount?.[recipient] ?? 0) <= 0) return;

  const users = db.collection("users");
  const [prefs, recipientBlock, senderBlock, latestMessage] = await db.getAll(
    db.collection("user_preferences").doc(recipient),
    users.doc(recipient).collection("chat_blocks").doc(sender),
    users.doc(sender).collection("chat_blocks").doc(recipient),
    message.ref,
  );
  if (prefs.get("messageNotifications") === false || recipientBlock.exists ||
      senderBlock.exists || !latestMessage.exists ||
      latestMessage.get("isRead") === true) return;

  const devices = await users.doc(recipient).collection("rental_push_devices")
    .orderBy("updatedAt", "desc").limit(20).get();
  const registrations = new Map<string, QueryDocumentSnapshot>();
  for (const device of devices.docs) {
    const token = device.get("token");
    if (typeof token === "string" && token && !registrations.has(token)) {
      registrations.set(token, device);
    }
  }
  const tag = createHash("sha256").update(ref.id).digest("hex").slice(0, 32);

  await Promise.all([...registrations].map(async ([token, device]) => {
    const english = device.get("language") === "en";
    try {
      await getMessaging().send({
        token,
        notification: {
          title: english ? "New Griyo message" : "Griyo-তে নতুন মেসেজ",
          body: english ?
            "Tap to open your conversation." : "চ্যাট খুলতে এখানে চাপুন।",
        },
        data: {
          type: "chat_message",
          conversationId: ref.id,
          recipientId: recipient,
        },
        android: {notification: {tag}},
        apns: {headers: {"apns-collapse-id": tag}},
      });
    } catch (error) {
      const code = (error as {code?: string}).code;
      if (code === "messaging/invalid-registration-token" ||
          code === "messaging/registration-token-not-registered") {
        await db.runTransaction(async (transaction) => {
          const latest = await transaction.get(device.ref);
          if (latest.get("token") === token) transaction.delete(device.ref);
        });
      } else {
        logger.warn("Chat push could not be delivered", {code});
      }
    }
  }));
});
