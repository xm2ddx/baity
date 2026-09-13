// Copies the four Firebase client identifiers the app needs from
// apps/mobile/android/app/google-services.json into the local, git-ignored
// .env.mobile.json, which tools/run-mobile.ps1 passes to Flutter.
// Prints key names and lengths only, never values. Existing keys are kept.
//
//   node tools/firebase-env.mjs
import {existsSync, readFileSync, writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const servicesPath = `${root}apps/mobile/android/app/google-services.json`;
const envPath = `${root}.env.mobile.json`;
const packageName = 'com.bayti.dev.bayti';

if (!existsSync(servicesPath)) {
  console.error('Missing apps/mobile/android/app/google-services.json (see docs/FIREBASE_SETUP.md).');
  process.exit(2);
}
const services = JSON.parse(readFileSync(servicesPath, 'utf8'));
const client = (services.client ?? []).find(
  (entry) => entry?.client_info?.android_client_info?.package_name === packageName,
);
if (!client) {
  const listed = (services.client ?? []).map(
    (entry) => entry?.client_info?.android_client_info?.package_name,
  );
  console.error(`No Android app for ${packageName} in the file; it lists ${JSON.stringify(listed)}.`);
  process.exit(3);
}
const values = {
  FIREBASE_API_KEY: client.api_key?.[0]?.current_key,
  FIREBASE_ANDROID_APP_ID: client.client_info?.mobilesdk_app_id,
  FIREBASE_MESSAGING_SENDER_ID: services.project_info?.project_number,
  FIREBASE_PROJECT_ID: services.project_info?.project_id,
};
const missing = Object.entries(values)
  .filter(([, value]) => typeof value !== 'string' || value.trim() === '')
  .map(([key]) => key);
if (missing.length > 0) {
  console.error(`google-services.json has no value for: ${missing.join(', ')}`);
  process.exit(4);
}
const env = existsSync(envPath) ? JSON.parse(readFileSync(envPath, 'utf8')) : {};
Object.assign(env, values);
// LF only: the formatter check rejected CRLF in this file before.
writeFileSync(envPath, `${JSON.stringify(env, null, 2)}\n`);
for (const [key, value] of Object.entries(values)) {
  console.log(`${key}: set (${value.length} chars)`);
}
console.log(`.env.mobile.json keys: ${Object.keys(env).join(', ')}`);
