const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");

let testEnv;
const PROJECT_ID = process.env.GCP_PROJECT || "demo-no-project";
const ADMIN_UID = "admin_leonid";
const ADMIN_EMAIL = "leonidleon582@gmail.com";
const ALICE_UID = "alice_123";
const BOB_UID = "bob_456";
const CHARLIE_UID = "charlie_789";

const [emulatorHost, emulatorPortStr] = (process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8085").split(":");
const emulatorPort = parseInt(emulatorPortStr, 10);

function adminContext(verified = true) {
  return testEnv.authenticatedContext(ADMIN_UID, {
    email: ADMIN_EMAIL,
    email_verified: verified,
  });
}

function userContext(uid, email = `${uid}@example.com`) {
  return testEnv.authenticatedContext(uid, {
    email,
    email_verified: true,
  });
}

function baseProfilePayload(uid, displayName, isAdmin = false, badges = []) {
  const now = new Date(Date.now() - 2000);
  return {
    uid,
    displayName,
    extraNicknames: [],
    searchableNicknames: [],
    badges,
    isAdmin,
    verified: isAdmin,
    shortNicknameAllowed: false,
    hasPendingMedia: false,
    pendingMediaType: "none",
    bannerKind: "none",
    fullListensCount: 0,
    isDiscoverable: true,
    createdAt: now,
    updatedAt: now,
  };
}

before(async () => {
  const rules = fs.readFileSync("./firestore.rules", "utf8");
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules,
      host: emulatorHost,
      port: emulatorPort,
    },
  });
});

after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

beforeEach(async () => {
  if (testEnv) {
    await testEnv.clearFirestore();
  }
});

test("Unauthenticated users are rejected across all collections", async () => {
  const unauthDb = testEnv.unauthenticatedContext().firestore();
  await assertFails(unauthDb.collection("users").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("publicProfiles").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("profileMedia").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("pendingProfileMedia").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("usernames").doc("alice_nick").get());
  await assertFails(unauthDb.collection("nicknameRequests").doc("req_1").get());
  await assertFails(unauthDb.collection("shortNicknameAccessRequests").doc("s_1").get());
  await assertFails(unauthDb.collection("chatKeys").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("chats").doc("alice_bob").get());
  await assertFails(unauthDb.collection("customEmojis").doc("em_1").get());
  await assertFails(unauthDb.collection("messageReports").doc("rep_1").get());
});

test("Owner private prefs work with strict PII isolation", async () => {
  const aliceDb = userContext(ALICE_UID, "alice@example.com").firestore();
  const bobDb = userContext(BOB_UID, "bob@example.com").firestore();
  const created = new Date(Date.now() - 5000);

  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).set({
      userId: ALICE_UID,
      email: "alice@example.com",
      darkTheme: true,
      accentPalette: "platinum",
      favoriteTrackKeys: [],
      lastPositionMs: 0,
      createdAt: created,
      updatedAt: created,
    })
  );

  await assertFails(bobDb.collection("users").doc(ALICE_UID).get());
  await assertFails(aliceDb.collection("users").get());
  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).update({
      accentPalette: "cobalt",
      updatedAt: new Date(Date.now() - 1000),
    })
  );
  await assertFails(
    aliceDb.collection("users").doc(ALICE_UID).update({
      accentPalette: "neon_fake",
      updatedAt: new Date(Date.now() - 1000),
    })
  );
});

test("Normal user creates public profile cleanly but cannot escalate privileges or forge verified/short access", async () => {
  const aliceDb = userContext(ALICE_UID).firestore();
  const spoofAdminDb = adminContext(false).firestore();

  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(
      baseProfilePayload(ALICE_UID, "Alice", true, ["admin"])
    )
  );
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set({
      ...baseProfilePayload(ALICE_UID, "Alice", false, []),
      verified: true,
    })
  );
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set({
      ...baseProfilePayload(ALICE_UID, "Alice", false, []),
      shortNicknameAllowed: true,
    })
  );

  await assertFails(
    spoofAdminDb.collection("publicProfiles").doc(ADMIN_UID).set(
      baseProfilePayload(ADMIN_UID, "Spoof", true, ["admin"])
    )
  );

  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(
      baseProfilePayload(ALICE_UID, "Alice", false, [])
    )
  );

  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      verified: true,
      updatedAt: new Date(Date.now() - 1000),
    })
  );
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      shortNicknameAllowed: true,
      updatedAt: new Date(Date.now() - 1000),
    })
  );
});

test("Two-stage short nickname flow (4-12 default, access request -> 3-16) and max 5 extra limit", async () => {
  const adminDb = adminContext(true).firestore();
  const aliceDb = userContext(ALICE_UID).firestore();
  const now = new Date(Date.now() - 5000);

  await assertSucceeds(
    adminDb.collection("publicProfiles").doc(ADMIN_UID).set(
      baseProfilePayload(ADMIN_UID, "Leonid", true, ["admin"])
    )
  );
  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(
      baseProfilePayload(ALICE_UID, "Alice")
    )
  );

  // Without shortNicknameAllowed: 3 chars fails, 13 chars fails, 4-12 chars succeeds
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_3_early").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "azi",
      requestedNicknameLower: "azi",
      kind: "primary",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_13_early").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "AliceTooLong1",
      requestedNicknameLower: "alicetoolong1",
      kind: "primary",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );
  await assertSucceeds(
    aliceDb.collection("nicknameRequests").doc("req_4_ok").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Azi4",
      requestedNicknameLower: "azi4",
      kind: "primary",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Stage 1: Request access to 3+ char nicknames
  await assertSucceeds(
    aliceDb.collection("shortNicknameAccessRequests").doc("sreq_1").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      reason: "Хочу короткий ник @azi для своего музыкального канала",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Alice cannot self-approve access request
  await assertFails(
    aliceDb.collection("shortNicknameAccessRequests").doc("sreq_1").update({
      status: "approved",
      reviewedByUid: ALICE_UID,
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Chief admin approves access request + sets shortNicknameAllowed: true in batch
  const t2 = new Date(Date.now() - 1000);
  const accessBatch = adminDb.batch();
  accessBatch.update(adminDb.collection("publicProfiles").doc(ALICE_UID), {
    shortNicknameAllowed: true,
    updatedAt: t2,
  });
  accessBatch.update(adminDb.collection("shortNicknameAccessRequests").doc("sreq_1"), {
    status: "approved",
    reviewedByUid: ADMIN_UID,
    updatedAt: t2,
  });
  await assertSucceeds(accessBatch.commit());

  // Stage 2: Now Alice can request 3..16 char nicknames, while 17 still fails
  await assertSucceeds(
    aliceDb.collection("nicknameRequests").doc("req_3_now_ok").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "azi",
      requestedNicknameLower: "azi",
      kind: "primary",
      status: "pending",
      createdAt: t2,
      updatedAt: t2,
    })
  );
  await assertSucceeds(
    aliceDb.collection("nicknameRequests").doc("req_16_ok").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Alice_Wave_12345",
      requestedNicknameLower: "alice_wave_12345",
      kind: "extra",
      requestReason: "Второй никнейм",
      status: "pending",
      createdAt: t2,
      updatedAt: t2,
    })
  );
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_17_fail").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Alice_Wave_123456",
      requestedNicknameLower: "alice_wave_123456",
      kind: "primary",
      status: "pending",
      createdAt: t2,
      updatedAt: t2,
    })
  );

  // Max 5 extra nicknames enforced
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await ctx.firestore().collection("publicProfiles").doc(ALICE_UID).update({
      extraNicknames: ["nick_1", "nick_2", "nick_3", "nick_4", "nick_5"],
    });
  });

  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_extra_6").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "nick_6",
      requestedNicknameLower: "nick_6",
      kind: "extra",
      requestReason: "Шестой никнейм не должен пройти",
      status: "pending",
      createdAt: t2,
      updatedAt: t2,
    })
  );
});

test("Pending avatar/banner moderation hides pending media from others until Chief Admin approves", async () => {
  const adminDb = adminContext(true).firestore();
  const aliceDb = userContext(ALICE_UID).firestore();
  const bobDb = userContext(BOB_UID).firestore();
  const now = new Date(Date.now() - 2000);

  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(
      baseProfilePayload(ALICE_UID, "Alice")
    )
  );

  const Blob = aliceDb.app.firebase.firestore.Blob;
  const pendingAvatar = Blob.fromUint8Array(new Uint8Array(1024));
  const pendingVideo = Blob.fromUint8Array(new Uint8Array(64000));

  // Regular user cannot directly write into public profileMedia/{uid}
  await assertFails(
    aliceDb.collection("profileMedia").doc(ALICE_UID).set({
      userId: ALICE_UID,
      avatarBytes: pendingAvatar,
      avatarMimeType: "image/webp",
      bannerKind: "none",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Owner uploads to pendingProfileMedia/{uid}
  await assertSucceeds(
    aliceDb.collection("pendingProfileMedia").doc(ALICE_UID).set({
      userId: ALICE_UID,
      requesterDisplayName: "Alice",
      hasAvatar: true,
      avatarBytes: pendingAvatar,
      avatarMimeType: "image/webp",
      hasBanner: true,
      bannerBytes: pendingVideo,
      bannerKind: "video",
      bannerMimeType: "video/mp4",
      bannerWidth: 720,
      bannerHeight: 304,
      bannerDurationMs: 4200,
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Owner reads own pending media; Bob CANNOT read Alice's pending media
  await assertSucceeds(aliceDb.collection("pendingProfileMedia").doc(ALICE_UID).get());
  await assertFails(bobDb.collection("pendingProfileMedia").doc(ALICE_UID).get());

  // Chief admin reads pending media & promotes it into profileMedia/{uid}
  await assertSucceeds(adminDb.collection("pendingProfileMedia").doc(ALICE_UID).get());
  const approveBatch = adminDb.batch();
  const t2 = new Date(Date.now() - 500);
  approveBatch.set(adminDb.collection("profileMedia").doc(ALICE_UID), {
    userId: ALICE_UID,
    avatarBytes: pendingAvatar,
    avatarMimeType: "image/webp",
    bannerBytes: pendingVideo,
    bannerKind: "video",
    bannerMimeType: "video/mp4",
    bannerWidth: 720,
    bannerHeight: 304,
    bannerDurationMs: 4200,
    createdAt: t2,
    updatedAt: t2,
  });
  approveBatch.update(adminDb.collection("publicProfiles").doc(ALICE_UID), {
    avatarUpdatedAt: 1700000000000,
    bannerKind: "video",
    bannerUpdatedAt: 1700000000000,
    bannerMimeType: "video/mp4",
    hasPendingMedia: false,
    pendingMediaType: "none",
    updatedAt: t2,
  });
  approveBatch.delete(adminDb.collection("pendingProfileMedia").doc(ALICE_UID));
  await assertSucceeds(approveBatch.commit());

  // Now Bob can see the approved profileMedia
  await assertSucceeds(bobDb.collection("profileMedia").doc(ALICE_UID).get());
});

test("100 full listens rule enforces +1 increment and forbids early listener_100 unlock", async () => {
  const aliceDb = userContext(ALICE_UID).firestore();

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminBypass = ctx.firestore();
    const now = new Date(Date.now() - 10000);
    await adminBypass.collection("publicProfiles").doc(ALICE_UID).set({
      ...baseProfilePayload(ALICE_UID, "Alice"),
      fullListensCount: 98,
      createdAt: now,
      updatedAt: now,
    });
  });

  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      fullListensCount: 100,
      badges: ["listener_100"],
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      fullListensCount: 99,
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  const batch = aliceDb.batch();
  const profileRef = aliceDb.collection("publicProfiles").doc(ALICE_UID);
  const badgeRef = profileRef.collection("badges").doc("listener_100");
  const now = new Date(Date.now() - 500);
  batch.update(profileRef, {
    fullListensCount: 100,
    badges: ["listener_100"],
    updatedAt: now,
  });
  batch.set(badgeRef, {
    badgeId: "listener_100",
    title: "100 прослушиваний",
    description: "Прослушано 100 треков полностью (95%+ без перемотки вперёд).",
    iconKey: "headphones_100",
    grantedByUid: ALICE_UID,
    createdAt: now,
  });
  await assertSucceeds(batch.commit());
});

test("Encrypted chat requests, E2EE messages, per-user reactions, zero admin read, and reports", async () => {
  const adminDb = adminContext(true).firestore();
  const aliceDb = userContext(ALICE_UID).firestore();
  const bobDb = userContext(BOB_UID).firestore();
  const charlieDb = userContext(CHARLIE_UID).firestore();
  const now = new Date(Date.now() - 4000);

  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(baseProfilePayload(ALICE_UID, "Alice"))
  );
  await assertSucceeds(
    bobDb.collection("publicProfiles").doc(BOB_UID).set(baseProfilePayload(BOB_UID, "Bob"))
  );

  // Publish public X25519 keys
  await assertSucceeds(
    aliceDb.collection("chatKeys").doc(ALICE_UID).set({
      uid: ALICE_UID,
      publicKeyB64: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
      updatedAt: now,
    })
  );
  await assertFails(
    bobDb.collection("chatKeys").doc(ALICE_UID).set({
      uid: ALICE_UID,
      publicKeyB64: "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
      updatedAt: now,
    })
  );

  const chatId = `${ALICE_UID}_${BOB_UID}`;
  const reqId = `${ALICE_UID}_${BOB_UID}`;

  // Alice sends chat request to Bob
  await assertSucceeds(
    aliceDb.collection("chatRequests").doc(reqId).set({
      fromUid: ALICE_UID,
      toUid: BOB_UID,
      fromDisplayName: "Alice",
      fromNickname: "alice",
      toDisplayName: "Bob",
      toNickname: "bob",
      chatId,
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Chief admin & Charlie CANNOT read private chat request
  await assertFails(adminDb.collection("chatRequests").doc(reqId).get());
  await assertFails(charlieDb.collection("chatRequests").doc(reqId).get());

  // Bob cannot create chat without accepting request; batch accept creates chat cleanly
  const acceptTime = new Date(Date.now() - 2000);
  const acceptBatch = bobDb.batch();
  acceptBatch.set(bobDb.collection("chats").doc(chatId), {
    chatId,
    participantUids: [ALICE_UID, BOB_UID],
    acceptedRequestId: reqId,
    lastMessageAtMs: 0,
    createdAt: acceptTime,
    updatedAt: acceptTime,
  });
  acceptBatch.update(bobDb.collection("chatRequests").doc(reqId), {
    status: "accepted",
    updatedAt: acceptTime,
  });
  await assertSucceeds(acceptBatch.commit());

  // Alice sends encrypted text message
  const msgRef = aliceDb.collection("chats").doc(chatId).collection("messages").doc("msg_1");
  await assertSucceeds(
    msgRef.set({
      messageId: "msg_1",
      senderUid: ALICE_UID,
      kind: "text",
      ciphertextB64: "ZmFrZV9jaXBoZXJ0ZXh0",
      nonceB64: "MTIzNDU2Nzg5MDEy",
      senderPubKeyB64: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
      mediaDurationMs: 0,
      reactions: {},
      createdAtMs: Date.now() - 1000,
      createdAt: new Date(Date.now() - 1000),
    })
  );

  // Zero admin & zero outsider read access on private E2EE chats & messages!
  await assertFails(adminDb.collection("chats").doc(chatId).get());
  await assertFails(adminDb.collection("chats").doc(chatId).collection("messages").doc("msg_1").get());
  await assertFails(charlieDb.collection("chats").doc(chatId).collection("messages").doc("msg_1").get());

  // Bob reacts to Alice's message; Bob cannot overwrite Alice's reaction entry!
  await assertSucceeds(
    bobDb.collection("chats").doc(chatId).collection("messages").doc("msg_1").update({
      [`reactions.${BOB_UID}`]: "🔥",
    })
  );
  await assertFails(
    bobDb.collection("chats").doc(chatId).collection("messages").doc("msg_1").update({
      [`reactions.${ALICE_UID}`]: "💀",
    })
  );

  // Bob reports Alice's message to Chief Admin
  await assertSucceeds(
    bobDb.collection("messageReports").doc("rep_1").set({
      reportId: "rep_1",
      chatId,
      messageId: "msg_1",
      reporterUid: BOB_UID,
      reportedUid: ALICE_UID,
      reason: "Оскорбление в сообщении",
      messageKind: "text",
      reportedContentPreview: "Пример текста жалобы",
      status: "pending",
      createdAt: new Date(Date.now() - 500),
      updatedAt: new Date(Date.now() - 500),
    })
  );

  // Charlie cannot read Bob's report; Chief admin can read & mark reviewed
  await assertFails(charlieDb.collection("messageReports").doc("rep_1").get());
  await assertSucceeds(adminDb.collection("messageReports").doc("rep_1").get());
  await assertSucceeds(
    adminDb.collection("messageReports").doc("rep_1").update({
      status: "reviewed",
      adminNote: "Предупреждение вынесено",
      reviewedByUid: ADMIN_UID,
      updatedAt: new Date(Date.now() - 100),
    })
  );
});

test("Custom animated emojis require Chief Admin approval before others can see them", async () => {
  const adminDb = adminContext(true).firestore();
  const aliceDb = userContext(ALICE_UID).firestore();
  const bobDb = userContext(BOB_UID).firestore();
  const now = new Date(Date.now() - 2000);
  const Blob = aliceDb.app.firebase.firestore.Blob;
  const emojiBytes = Blob.fromUint8Array(new Uint8Array(256));

  await assertSucceeds(
    aliceDb.collection("customEmojis").doc("em_1").set({
      emojiId: "em_1",
      creatorUid: ALICE_UID,
      creatorDisplayName: "Alice",
      title: "CatVibe",
      mediaKind: "gif",
      mimeType: "image/gif",
      mediaBytes: emojiBytes,
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Bob cannot see pending emoji; Alice & Chief Admin can
  await assertSucceeds(aliceDb.collection("customEmojis").doc("em_1").get());
  await assertFails(bobDb.collection("customEmojis").doc("em_1").get());
  await assertSucceeds(adminDb.collection("customEmojis").doc("em_1").get());

  // Chief admin approves emoji
  await assertSucceeds(
    adminDb.collection("customEmojis").doc("em_1").update({
      status: "approved",
      reviewedByUid: ADMIN_UID,
      updatedAt: new Date(Date.now() - 500),
    })
  );

  // Now Bob sees approved emoji!
  await assertSucceeds(bobDb.collection("customEmojis").doc("em_1").get());
});

test("Friend-only E2EE voice calls enforce accepted chat, state machine, terminal locking, and frame rules", async () => {
  const adminDb = adminContext(true).firestore();
  const aliceDb = userContext(ALICE_UID).firestore();
  const bobDb = userContext(BOB_UID).firestore();
  const charlieDb = userContext(CHARLIE_UID).firestore();
  const unauthDb = testEnv.unauthenticatedContext().firestore();
  const now = new Date(Date.now() - 4000);

  await assertFails(unauthDb.collection("calls").doc("call_1").get());

  // Seed Alice & Bob profiles + accepted chat thread, while Charlie has NO chat with Alice
  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(baseProfilePayload(ALICE_UID, "Alice"))
  );
  await assertSucceeds(
    bobDb.collection("publicProfiles").doc(BOB_UID).set(baseProfilePayload(BOB_UID, "Bob"))
  );
  await assertSucceeds(
    charlieDb.collection("publicProfiles").doc(CHARLIE_UID).set(baseProfilePayload(CHARLIE_UID, "Charlie"))
  );

  const chatId = `${ALICE_UID}_${BOB_UID}`;
  const reqId = `${ALICE_UID}_${BOB_UID}`;
  await assertSucceeds(
    aliceDb.collection("chatRequests").doc(reqId).set({
      fromUid: ALICE_UID,
      toUid: BOB_UID,
      fromDisplayName: "Alice",
      toDisplayName: "Bob",
      chatId,
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );
  const acceptBatch = bobDb.batch();
  acceptBatch.set(bobDb.collection("chats").doc(chatId), {
    chatId,
    participantUids: [ALICE_UID, BOB_UID],
    acceptedRequestId: reqId,
    lastMessageAtMs: 0,
    createdAt: now,
    updatedAt: now,
  });
  acceptBatch.update(bobDb.collection("chatRequests").doc(reqId), {
    status: "accepted",
    updatedAt: now,
  });
  await assertSucceeds(acceptBatch.commit());

  // Non-friend call (Alice -> Charlie) MUST fail
  await assertFails(
    aliceDb.collection("calls").doc("call_stranger").set({
      callId: "call_stranger",
      chatId,
      callerUid: ALICE_UID,
      calleeUid: CHARLIE_UID,
      participantUids: [ALICE_UID, CHARLIE_UID],
      callerDisplayName: "Alice",
      calleeDisplayName: "Charlie",
      callKind: "voice",
      status: "ringing",
      callerMuted: false,
      calleeMuted: false,
      startedAtMs: 0,
      endedAtMs: 0,
      createdAt: now,
      updatedAt: now,
    })
  );

  // Valid friend call (Alice -> Bob) succeeds
  await assertSucceeds(
    aliceDb.collection("calls").doc("call_1").set({
      callId: "call_1",
      chatId,
      callerUid: ALICE_UID,
      calleeUid: BOB_UID,
      participantUids: [ALICE_UID, BOB_UID],
      callerDisplayName: "Alice",
      calleeDisplayName: "Bob",
      callKind: "voice",
      status: "ringing",
      callerMuted: false,
      calleeMuted: false,
      startedAtMs: 0,
      endedAtMs: 0,
      createdAt: now,
      updatedAt: now,
    })
  );

  // Outsiders & Chief Admin CANNOT read private call
  await assertFails(charlieDb.collection("calls").doc("call_1").get());
  await assertFails(adminDb.collection("calls").doc("call_1").get());

  // Unfiltered list fails, participant-filtered list with limit succeeds
  await assertFails(aliceDb.collection("calls").limit(10).get());
  await assertSucceeds(
    bobDb.collection("calls").where("participantUids", "array-contains", BOB_UID).limit(10).get()
  );

  // Frames blocked while still ringing
  await assertFails(
    aliceDb.collection("calls").doc("call_1").collection("frames").doc("f_0").set({
      frameId: "f_0",
      senderUid: ALICE_UID,
      participantUids: [ALICE_UID, BOB_UID],
      seq: 0,
      ciphertextB64: "ZmFrZV9hdWRpbw==",
      nonceB64: "MTIzNDU2Nzg5MDEy",
      senderPubKeyB64: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
      createdAtMs: Date.now(),
      createdAt: now,
    })
  );

  // Caller cannot force-accept own call; callee Bob can accept
  await assertFails(
    aliceDb.collection("calls").doc("call_1").update({
      status: "active",
      startedAtMs: Date.now(),
      updatedAt: new Date(Date.now() - 1000),
    })
  );
  await assertSucceeds(
    bobDb.collection("calls").doc("call_1").update({
      status: "active",
      startedAtMs: Date.now(),
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Encrypted frame succeeds while active, participant-scoped list & delete succeed
  await assertSucceeds(
    aliceDb.collection("calls").doc("call_1").collection("frames").doc("f_1").set({
      frameId: "f_1",
      senderUid: ALICE_UID,
      participantUids: [ALICE_UID, BOB_UID],
      seq: 1,
      ciphertextB64: "ZmFrZV9hdWRpbw==",
      nonceB64: "MTIzNDU2Nzg5MDEy",
      senderPubKeyB64: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
      createdAtMs: Date.now(),
      createdAt: new Date(Date.now() - 900),
    })
  );
  await assertFails(charlieDb.collection("calls").doc("call_1").collection("frames").doc("f_1").get());
  await assertSucceeds(
    bobDb.collection("calls").doc("call_1").collection("frames")
      .where("participantUids", "array-contains", BOB_UID)
      .limit(20)
      .get()
  );
  await assertSucceeds(bobDb.collection("calls").doc("call_1").collection("frames").doc("f_1").delete());

  // Caller toggles own mute, cannot toggle callee's mute
  await assertSucceeds(
    aliceDb.collection("calls").doc("call_1").update({
      callerMuted: true,
      updatedAt: new Date(Date.now() - 500),
    })
  );
  await assertFails(
    aliceDb.collection("calls").doc("call_1").update({
      calleeMuted: true,
      updatedAt: new Date(Date.now() - 500),
    })
  );

  // Bob ends call -> terminal state locked!
  await assertSucceeds(
    bobDb.collection("calls").doc("call_1").update({
      status: "ended",
      endedByUid: BOB_UID,
      endedAtMs: Date.now(),
      updatedAt: new Date(Date.now() - 200),
    })
  );
  await assertFails(
    aliceDb.collection("calls").doc("call_1").update({
      callerMuted: false,
      updatedAt: new Date(Date.now() - 100),
    })
  );
});

test("Chief admin re-entry skips existing badges/admin createdAt overwrite", async () => {
  const adminDb = adminContext(true).firestore();
  const initialCreatedAt = new Date(Date.now() - 60000);
  const laterUpdatedAt = new Date(Date.now() - 1000);

  // Seed legacy profile missing verified/shortNicknameAllowed and existing badges/admin
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await db.collection("publicProfiles").doc(ADMIN_UID).set({
      uid: ADMIN_UID,
      displayName: "Leonid",
      extraNicknames: [],
      searchableNicknames: [],
      badges: ["admin"],
      isAdmin: true,
      verified: false,
      shortNicknameAllowed: false,
      hasPendingMedia: false,
      pendingMediaType: "none",
      bannerKind: "none",
      fullListensCount: 0,
      isDiscoverable: true,
      createdAt: initialCreatedAt,
      updatedAt: initialCreatedAt,
    });
    await db.collection("publicProfiles").doc(ADMIN_UID).collection("badges").doc("admin").set({
      badgeId: "admin",
      title: "Главный администратор",
      description: "Создатель и главный администратор Azi Player",
      iconKey: "shield_crown",
      grantedByUid: ADMIN_UID,
      createdAt: initialCreatedAt,
    });
  });

  // Unverified email claim for admin fails when escalating verified false -> true
  const unverifiedAdminDb = adminContext(false).firestore();
  await assertFails(
    unverifiedAdminDb.collection("publicProfiles").doc(ADMIN_UID).update({
      verified: true,
      updatedAt: new Date(Date.now() - 1500),
    })
  );

  // Old buggy behavior: overwriting existing badges/admin with a new createdAt triggers PERMISSION_DENIED
  await assertFails(
    adminDb.collection("publicProfiles").doc(ADMIN_UID).collection("badges").doc("admin").set({
      badgeId: "admin",
      title: "Главный администратор",
      description: "Создатель и главный администратор Azi Player",
      iconKey: "shield_crown",
      grantedByUid: ADMIN_UID,
      createdAt: laterUpdatedAt,
    })
  );

  // Fixed behavior: only update profile flags when badge already exists
  await assertSucceeds(
    adminDb.collection("publicProfiles").doc(ADMIN_UID).update({
      isAdmin: true,
      verified: true,
      shortNicknameAllowed: true,
      badges: ["admin"],
      updatedAt: laterUpdatedAt,
    })
  );
});

