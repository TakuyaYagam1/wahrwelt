#!/usr/bin/env node

import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";

const artifactArgument = process.argv[2];
if (
  !artifactArgument
  || !fs.lstatSync(artifactArgument, { throwIfNoEntry: false })?.isDirectory()
) {
  process.stderr.write(`usage: ${process.argv[1]} ARTIFACT\n`);
  process.exit(64);
}
const artifact = path.resolve(artifactArgument);

const expectedFiles = [
  "shell.qml",
  "TransitionController.qml",
  "transition-model.js",
  "assets/caelestia.svg",
  "assets/illogical-impulse.svg",
  "assets/meowrch.png",
  "assets/noctalia.svg",
  "shaders/honeycomb.frag",
  "shaders/honeycomb.frag.qsb",
  "shaders/LICENSE-Noctalia-MIT.txt",
];

const artifactFiles = new Map();
const pendingDirectories = [artifact];
while (pendingDirectories.length > 0) {
  const directory = pendingDirectories.pop();
  for (const name of fs.readdirSync(directory)) {
    const absolute = path.join(directory, name);
    const relative = path.relative(artifact, absolute);
    assert.ok(relative !== "" && !relative.startsWith(`..${path.sep}`)
      && !path.isAbsolute(relative), `artifact path escapes root: ${absolute}`);

    const entry = fs.lstatSync(absolute);
    if (entry.isDirectory()) {
      pendingDirectories.push(absolute);
    } else {
      assert.ok(entry.isFile(),
        `artifact entry must be a regular file or directory: ${relative}`);
      artifactFiles.set(relative, absolute);
    }
  }
}

for (const file of expectedFiles) {
  assert.ok(artifactFiles.has(file), `managed transition artifact is missing ${file}`);
}

assert.ok(fs.statSync(path.join(artifact, "shaders/honeycomb.frag.qsb")).size > 0,
  "compiled honeycomb shader must be nonempty");

const modelSource = fs.readFileSync(path.join(artifact, "transition-model.js"), "utf8");
const transitionModel = {};
vm.createContext(transitionModel);
vm.runInContext(modelSource, transitionModel);
for (const [profile, bridgeDurationMs, totalDurationMs, logo] of [
  ["caelestia", 3000, 9000, "assets/caelestia.svg"],
  ["noctalia", 3000, 9000, "assets/noctalia.svg"],
  ["meowrch", 3000, 9000, "assets/meowrch.png"],
  ["end4", 5000, 11000, "assets/illogical-impulse.svg"],
  ["end4-pc", 5000, 11000, "assets/illogical-impulse.svg"],
]) {
  const model = transitionModel.create(["contract-screen"], profile);
  assert.equal(model.outgoingDurationMs, 3000,
    `${profile} old shell cover contract must be exactly 3000 ms`);
  assert.equal(model.bridgeDurationMs, bridgeDurationMs,
    `${profile} opaque handoff contract`);
  assert.equal(model.incomingDurationMs, 3000,
    `${profile} new shell reveal contract must be exactly 3000 ms`);
  assert.equal(model.totalDurationMs, totalDurationMs,
    `${profile} complete visible transition contract`);
  assert.equal(model.targetLogoAsset, logo, `${profile} target logo artifact contract`);
  assert.equal(model.bridgeTickCount, bridgeDurationMs / 1000,
    `${profile} must expose one discrete countdown tick per covered second`);
  assert.equal(transitionModel.bridgeTicksConsumed(model, 1), bridgeDurationMs / 1000,
    `${profile} must consume every countdown tick at the bridge boundary`);
}

const shellSource = fs.readFileSync(path.join(artifact, "shell.qml"), "utf8");
assert.match(shellSource, /id:\s*neutralVeilSource/,
  "transition artifact must contain the opaque handoff veil");
assert.match(shellSource,
  /Image\s*\{[\s\S]*id:\s*targetLogo[\s\S]*anchors\.centerIn:\s*parent[\s\S]*source:\s*root\.targetLogoSource/,
  "transition artifact must center the exact target logo on its handoff veil");
assert.match(shellSource,
  /id:\s*bridgeTicks[\s\S]*visible:\s*root\.transitionState === "covered"[\s\S]*bridgeTickCount/,
  "transition artifact must show the profile-specific graphical countdown below the logo");
assert.match(shellSource,
  /id:\s*neutralVeilSource[\s\S]*readonly property real pulse:\s*0\.5\s*-\s*0\.5\s*\*\s*Math\.cos\(root\.bridgeProgress\s*\*\s*Math\.PI\s*\*\s*2\.0\s*\*\s*\(controller\.transitionModel\s*\?\s*controller\.transitionModel\.bridgeTickCount\s*:\s*0\)\)/,
  "transition artifact must pulse the opaque veil once for every bridge tick");
assert.match(shellSource,
  /id:\s*neutralVeilSource[\s\S]*color:\s*Qt\.rgba\([\s\S]*neutralVeilSource\.pulse[\s\S]*1\.0\s*\)/,
  "transition artifact pulse must modulate the full-screen veil without reducing opacity");
assert.doesNotMatch(shellSource, /\bText\s*\{/,
  "transition artifact must keep the graphical countdown text-free");
assert.match(shellSource, /easing\.type: Easing\.InOutCubic/,
  "shell cover and reveal must use a smooth eased curve");

for (const asset of ["caelestia.svg", "illogical-impulse.svg", "noctalia.svg"]) {
  const assetSource = fs.readFileSync(path.join(artifact, "assets", asset), "utf8");
  assert.match(assetSource, /<svg\b/, `${asset} must remain an SVG in the transition artifact`);
}

const caelestiaLogoSource = fs.readFileSync(
  path.join(artifact, "assets/caelestia.svg"), "utf8");
assert.match(caelestiaLogoSource, /\.cls-1\s*\{\s*fill:\s*#fff;/,
  "Caelestia transition logo must retain its light foreground colour");
assert.match(caelestiaLogoSource, /\.cls-2\s*\{\s*fill:\s*#6ae5e1;/,
  "Caelestia transition logo must retain its cyan accent colour");
assert.equal((caelestiaLogoSource.match(/class="cls-1"/g) || []).length, 1,
  "Caelestia transition logo must render one light planet path");
assert.equal((caelestiaLogoSource.match(/class="cls-2"/g) || []).length, 4,
  "Caelestia transition logo must render four cyan accent paths");
assert.doesNotMatch(caelestiaLogoSource, /\bfill\s*=/i,
  "Caelestia transition logo must not override its classes with fill attributes");
assert.doesNotMatch(caelestiaLogoSource, /style="[^"]*fill:/,
  "Caelestia transition logo must not override its visible brand palette");

const shaderSource = fs.readFileSync(
  path.join(artifact, "shaders/honeycomb.frag"), "utf8");
assert.match(shaderSource, /frozenAlpha \* globalFade/,
  "honeycomb edges must fade throughout each phase");

const notice = fs.readFileSync(
  path.join(artifact, "shaders/LICENSE-Noctalia-MIT.txt"), "utf8");
assert.match(notice, /^MIT License$/m, "shader artifact must retain the MIT notice");
assert.match(notice, /Permission is hereby granted/, "MIT grant text must be present");

const forbiddenMarker = Buffer.from("WlSessionLock");
for (const [file, absolute] of artifactFiles) {
  assert.equal(fs.readFileSync(absolute).includes(forbiddenMarker), false,
    `${file} must not use WlSessionLock`);
}

console.log(`OK shell transition artifact ${artifact}`);
