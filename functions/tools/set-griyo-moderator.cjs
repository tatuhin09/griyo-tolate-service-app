#!/usr/bin/env node

"use strict";

const {parseArgs} = require("node:util");
const {applicationDefault, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");

async function main() {
  const {values} = parseArgs({
    options: {
      project: {type: "string"},
      uid: {type: "string"},
      revoke: {type: "boolean"},
      apply: {type: "boolean"},
    },
  });
  if (!values.project || !values.uid) {
    throw new Error(
      "Usage: node tools/set-griyo-moderator.cjs " +
      "--project PROJECT --uid UID [--revoke] [--apply]",
    );
  }
  initializeApp({
    credential: applicationDefault(),
    projectId: values.project,
  });

  const auth = getAuth();
  const user = await auth.getUser(values.uid);
  if (user.disabled || user.providerData.length === 0) {
    throw new Error("Choose an active account with a sign-in method.");
  }

  const claims = {...user.customClaims};
  if (values.revoke) {
    delete claims.griyoModerator;
  } else {
    claims.griyoModerator = true;
  }
  const action = values.revoke ? "Revoke" : "Grant";
  if (values.apply) {
    await auth.setCustomUserClaims(user.uid, claims);
  }
  const mode = values.apply ? "APPLIED" : "DRY RUN";
  console.log(`[${mode}] ${action} moderation in ${values.project}: ${user.uid}`);
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
