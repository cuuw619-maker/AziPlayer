const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");

let testEnv;
const PROJECT_ID = process.env.GCP_PROJECT || "demo-no-project";
const ALICE_UID = "alice_123";
const BOB_UID = "bob_456";

const [emulatorHost, emulatorPortStr] = (process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8085").split(":");
const emulatorPort = parseInt(emulatorPortStr, 10);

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

test("Unauthenticated user cannot read or write user preferences", async () => {
  const unauthDb = testEnv.unauthenticatedContext().firestore();
  await assertFails(unauthDb.collection("users").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("users").get());
  await assertFails(
    unauthDb.collection("users").doc(ALICE_UID).set({
      userId: ALICE_UID,
      darkTheme: true,
      accentPalette: "platinum",
      favoriteTrackKeys: [],
      lastPositionMs: 0,
      createdAt: new Date(Date.now() - 1000),
      updatedAt: new Date(Date.now() - 1000),
    })
  );
});

test("Owner can create, read, and partially update preferences matching Kotlin writes", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const created = new Date(Date.now() - 5000);

  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).set({
      userId: ALICE_UID,
      darkTheme: true,
      accentPalette: "platinum",
      favoriteTrackKeys: [],
      lastPositionMs: 0,
      createdAt: created,
      updatedAt: created,
    })
  );

  await assertSucceeds(aliceDb.collection("users").doc(ALICE_UID).get());

  // Toggle theme partial update
  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).update({
      darkTheme: false,
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Accent palette partial update
  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).update({
      accentPalette: "cobalt",
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Favorites partial update
  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).update({
      favoriteTrackKeys: ["track_101", "track_202"],
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Playback resume partial update
  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).update({
      lastTrackKey: "track_101",
      lastPositionMs: 42500,
      updatedAt: new Date(Date.now() - 1000),
    })
  );
});

test("Cross-user access, list scraping, ghost fields, invalid palette, and immutable mutations are rejected", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const bobDb = testEnv.authenticatedContext(BOB_UID).firestore();
  const created = new Date(Date.now() - 5000);

  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).set({
      userId: ALICE_UID,
      darkTheme: true,
      accentPalette: "platinum",
      favoriteTrackKeys: [],
      lastPositionMs: 0,
      createdAt: created,
      updatedAt: created,
    })
  );

  // Invalid accent palette denied
  await assertFails(
    aliceDb.collection("users").doc(ALICE_UID).update({
      accentPalette: "neon_bogus",
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // Cross-user get/write denied
  await assertFails(bobDb.collection("users").doc(ALICE_UID).get());
  await assertFails(
    bobDb.collection("users").doc(ALICE_UID).update({
      darkTheme: false,
      updatedAt: new Date(Date.now() - 1000),
    })
  );

  // List collection denied
  await assertFails(aliceDb.collection("users").get());

  // Ghost field & @DocumentId id field denied
  await assertFails(
    bobDb.collection("users").doc(BOB_UID).set({
      id: BOB_UID,
      userId: BOB_UID,
      darkTheme: true,
      accentPalette: "platinum",
      favoriteTrackKeys: [],
      lastPositionMs: 0,
      createdAt: created,
      updatedAt: created,
    })
  );

  // Immutable createdAt mutation denied
  await assertFails(
    aliceDb.collection("users").doc(ALICE_UID).update({
      createdAt: new Date(Date.now() - 500),
      updatedAt: new Date(Date.now() - 500),
    })
  );

  // Tampered future timestamp denied
  await assertFails(
    bobDb.collection("users").doc(BOB_UID).set({
      userId: BOB_UID,
      darkTheme: true,
      accentPalette: "platinum",
      favoriteTrackKeys: [],
      lastPositionMs: 0,
      createdAt: new Date(Date.now() + 60000),
      updatedAt: new Date(Date.now() + 60000),
    })
  );
});
