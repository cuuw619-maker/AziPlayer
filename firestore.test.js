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
  await assertFails(unauthDb.collection("usernames").doc("alice_nick").get());
  await assertFails(unauthDb.collection("nicknameRequests").doc("req_1").get());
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

test("Normal user creates public profile cleanly but cannot escalate privileges or forge nicknames/badges", async () => {
  const aliceDb = userContext(ALICE_UID).firestore();
  const spoofAdminDb = adminContext(false).firestore(); // email_verified = false!

  // Cannot create profile with isAdmin=true, badges, or claimed nicknames
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(
      baseProfilePayload(ALICE_UID, "Alice", true, ["admin"])
    )
  );
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set({
      ...baseProfilePayload(ALICE_UID, "Alice", false, []),
      primaryNickname: "AliceAdmin",
      primaryNicknameLower: "aliceadmin",
    })
  );

  // Unverified admin email cannot create admin profile or grant badges
  await assertFails(
    spoofAdminDb.collection("publicProfiles").doc(ADMIN_UID).set(
      baseProfilePayload(ADMIN_UID, "Spoof", true, ["admin"])
    )
  );

  // Valid normal user profile creation
  await assertSucceeds(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).set(
      baseProfilePayload(ALICE_UID, "Alice", false, [])
    )
  );

  // Cannot grant self admin badge or change primaryNickname directly
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      badges: ["admin"],
      updatedAt: new Date(Date.now() - 1000),
    })
  );
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      primaryNickname: "AliceCustom",
      primaryNicknameLower: "alicecustom",
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Bounded search queries <= 30 succeed without composite index; unbounded queries fail
  await assertSucceeds(
    userContext(BOB_UID)
      .firestore()
      .collection("publicProfiles")
      .limit(20)
      .get()
  );
  await assertSucceeds(
    userContext(BOB_UID)
      .firestore()
      .collection("publicProfiles")
      .where("searchableNicknames", "array-contains", "alice")
      .limit(20)
      .get()
  );
  await assertFails(
    userContext(BOB_UID)
      .firestore()
      .collection("publicProfiles")
      .limit(50)
      .get()
  );
  await assertFails(
    userContext(BOB_UID).firestore().collection("publicProfiles").get()
  );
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

  // Skipping directly by +2 fails
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      fullListensCount: 100,
      badges: ["listener_100"],
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Incrementing 98 -> 99 works, but trying to attach listener_100 at 99 fails
  await assertFails(
    aliceDb.collection("publicProfiles").doc(ALICE_UID).update({
      fullListensCount: 99,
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

  // Incrementing 99 -> 100 unlocks listener_100 atomically with subcollection badge doc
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

test("Chief admin approves/rejects nickname requests with mandatory rejection reason and grants/revokes badges", async () => {
  const adminDb = adminContext(true).firestore();
  const aliceDb = userContext(ALICE_UID).firestore();
  const bobDb = userContext(BOB_UID).firestore();
  const now = new Date(Date.now() - 5000);

  // Chief admin creates own profile with admin badge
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

  // Invalid short or non-ASCII nickname request fails
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_bad1").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "abc",
      requestedNicknameLower: "abc",
      kind: "primary",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_bad2").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Алиса_1",
      requestedNicknameLower: "алиса_1",
      kind: "primary",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Valid primary nickname request succeeds
  await assertSucceeds(
    aliceDb.collection("nicknameRequests").doc("req_primary_1").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Alice_Wave",
      requestedNicknameLower: "alice_wave",
      kind: "primary",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Extra nickname request without reason fails; with reason succeeds
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_extra_no_reason").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Alice_Alt",
      requestedNicknameLower: "alice_alt",
      kind: "extra",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );
  await assertSucceeds(
    aliceDb.collection("nicknameRequests").doc("req_extra_1").set({
      requesterUid: ALICE_UID,
      requesterDisplayName: "Alice",
      requestedNickname: "Alice_Alt",
      requestedNicknameLower: "alice_alt",
      kind: "extra",
      requestReason: "Второй никнейм для лейбла",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    })
  );

  // Alice cannot approve her own request
  await assertFails(
    aliceDb.collection("nicknameRequests").doc("req_primary_1").update({
      status: "approved",
      reviewedByUid: ALICE_UID,
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Chief admin atomic approval batch for primary nickname
  const approveBatch = adminDb.batch();
  const reviewTime = new Date(Date.now() - 1000);
  approveBatch.set(adminDb.collection("usernames").doc("alice_wave"), {
    uid: ALICE_UID,
    nickname: "Alice_Wave",
    kind: "primary",
    approvedByUid: ADMIN_UID,
    isActive: true,
    createdAt: reviewTime,
  });
  approveBatch.update(adminDb.collection("publicProfiles").doc(ALICE_UID), {
    primaryNickname: "Alice_Wave",
    primaryNicknameLower: "alice_wave",
    searchableNicknames: ["alice_wave"],
    updatedAt: reviewTime,
  });
  approveBatch.update(adminDb.collection("nicknameRequests").doc("req_primary_1"), {
    status: "approved",
    reviewedByUid: ADMIN_UID,
    updatedAt: reviewTime,
  });
  await assertSucceeds(approveBatch.commit());

  // Duplicate request for already taken username fails
  await assertFails(
    bobDb.collection("nicknameRequests").doc("req_bob_dup").set({
      requesterUid: BOB_UID,
      requesterDisplayName: "Bob",
      requestedNickname: "ALICE_WAVE",
      requestedNicknameLower: "alice_wave",
      kind: "primary",
      status: "pending",
      createdAt: reviewTime,
      updatedAt: reviewTime,
    })
  );

  // Chief admin rejecting without rejectionReason fails; with reason succeeds
  await assertFails(
    adminDb.collection("nicknameRequests").doc("req_extra_1").update({
      status: "rejected",
      reviewedByUid: ADMIN_UID,
      updatedAt: new Date(Date.now() - 500),
    })
  );
  await assertSucceeds(
    adminDb.collection("nicknameRequests").doc("req_extra_1").update({
      status: "rejected",
      rejectionReason: "Никнейм зарезервирован для официального артиста",
      reviewedByUid: ADMIN_UID,
      updatedAt: new Date(Date.now() - 500),
    })
  );

  // Chief admin grants & revokes badge cleanly
  const grantBatch = adminDb.batch();
  grantBatch.update(adminDb.collection("publicProfiles").doc(ALICE_UID), {
    badges: ["vip_curator"],
    updatedAt: new Date(Date.now() - 300),
  });
  grantBatch.set(
    adminDb.collection("publicProfiles").doc(ALICE_UID).collection("badges").doc("vip_curator"),
    {
      badgeId: "vip_curator",
      title: "Куратор звука",
      description: "Выдано главным администратором",
      iconKey: "verified_curator",
      grantedByUid: ADMIN_UID,
      createdAt: new Date(Date.now() - 300),
    }
  );
  await assertSucceeds(grantBatch.commit());

  // Bob cannot revoke Alice's badge
  await assertFails(
    bobDb.collection("publicProfiles").doc(ALICE_UID).collection("badges").doc("vip_curator").delete()
  );

  // Chief admin revokes Alice's badge
  const revokeBatch = adminDb.batch();
  revokeBatch.update(adminDb.collection("publicProfiles").doc(ALICE_UID), {
    badges: [],
    updatedAt: new Date(Date.now() - 100),
  });
  revokeBatch.delete(
    adminDb.collection("publicProfiles").doc(ALICE_UID).collection("badges").doc("vip_curator")
  );
  await assertSucceeds(revokeBatch.commit());
});

test("Profile media enforces Blob byte size limits and ownership", async () => {
  const aliceDb = userContext(ALICE_UID).firestore();
  const bobDb = userContext(BOB_UID).firestore();
  const now = new Date(Date.now() - 2000);

  const Blob = aliceDb.app.firebase.firestore.Blob;
  const smallAvatar = Blob.fromUint8Array(new Uint8Array(1024));
  const smallVideo = Blob.fromUint8Array(new Uint8Array(64000));
  const oversizedVideo = Blob.fromUint8Array(new Uint8Array(730000));

  await assertSucceeds(
    aliceDb.collection("profileMedia").doc(ALICE_UID).set({
      userId: ALICE_UID,
      avatarBytes: smallAvatar,
      avatarMimeType: "image/jpeg",
      bannerBytes: smallVideo,
      bannerKind: "video",
      bannerMimeType: "video/mp4",
      bannerWidth: 720,
      bannerHeight: 304,
      bannerDurationMs: 4200,
      createdAt: now,
      updatedAt: now,
    })
  );

  // Public signed-in user can read compressed banner media, cannot list or overwrite
  await assertSucceeds(bobDb.collection("profileMedia").doc(ALICE_UID).get());
  await assertFails(bobDb.collection("profileMedia").get());
  await assertFails(
    bobDb.collection("profileMedia").doc(ALICE_UID).update({
      bannerKind: "none",
      updatedAt: new Date(Date.now() - 500),
    })
  );

  // Oversized Blob > 720 KB rejected
  await assertFails(
    aliceDb.collection("profileMedia").doc(ALICE_UID).update({
      bannerBytes: oversizedVideo,
      updatedAt: new Date(Date.now() - 500),
    })
  );
});
