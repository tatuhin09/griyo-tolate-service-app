"use strict";

const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const assert = require("node:assert/strict");

const source = fs.readFileSync(
  path.join(__dirname, "set-supabase-auth-role.cjs"),
  "utf8",
);

test("backfill is dry-run by default", () => {
  assert.match(source, /const APPLY = process\.argv\.includes\("--apply"\)/);
  assert.match(source, /if \(!APPLY\)/);
});

test("backfill preserves existing custom claims", () => {
  assert.match(source, /const existingClaims = user\.customClaims \?\? \{\}/);
  assert.match(source, /\.\.\.existingClaims/);
  assert.match(source, /role: "authenticated"/);
});

test("backfill targets only the Griyo Firebase project", () => {
  assert.match(source, /const PROJECT_ID = "tolet-app-724a3"/);
  assert.match(source, /projectId: PROJECT_ID/);
});
