#!/usr/bin/env node

"use strict";

const { applicationDefault, initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");

const PROJECT_ID = "tolet-app-724a3";
const APPLY = process.argv.includes("--apply");

initializeApp({
  credential: applicationDefault(),
  projectId: PROJECT_ID,
});

async function main() {
  const auth = getAuth();
  let pageToken;
  let scanned = 0;
  let alreadyReady = 0;
  let wouldUpdate = 0;
  let updated = 0;

  do {
    const page = await auth.listUsers(1000, pageToken);
    pageToken = page.pageToken;

    for (const user of page.users) {
      scanned += 1;
      const existingClaims = user.customClaims ?? {};

      if (existingClaims.role === "authenticated") {
        alreadyReady += 1;
        continue;
      }

      wouldUpdate += 1;

      if (!APPLY) {
        console.log(`[DRY RUN] ${user.uid}: would add role=authenticated`);
        continue;
      }

      await auth.setCustomUserClaims(user.uid, {
        ...existingClaims,
        role: "authenticated",
      });
      updated += 1;
      console.log(`[UPDATED] ${user.uid}`);
    }
  } while (pageToken);

  console.log("");
  console.log("========== GRIYO SUPABASE ROLE BACKFILL ==========");
  console.log(`Project: ${PROJECT_ID}`);
  console.log(`Mode: ${APPLY ? "APPLY" : "DRY RUN"}`);
  console.log(`Users scanned: ${scanned}`);
  console.log(`Already authenticated: ${alreadyReady}`);
  console.log(`Need role claim: ${wouldUpdate}`);
  console.log(`Updated: ${updated}`);

  if (!APPLY && wouldUpdate > 0) {
    console.log("");
    console.log("No users were changed.");
    console.log("Re-run with --apply after reviewing this output.");
  }
}

main().catch((error) => {
  console.error("Role backfill failed.");
  console.error(error);
  process.exitCode = 1;
});
