import { createHash, createPrivateKey, createPublicKey, sign, verify } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import assert from 'node:assert/strict';

const [mode, directory, tag, config] = process.argv.slice(2);
const publicBytes = Buffer.from(process.env.STREAMKIT_UPDATE_KEY ?? '', 'base64');
assert.equal(publicBytes.length, 32, 'Set STREAMKIT_UPDATE_KEY (raw Ed25519 public key in base64)');
const publicKey = createPublicKey({
  format: 'jwk', key: {kty: 'OKP', crv: 'Ed25519', x: publicBytes.toString('base64url')},
});

const manifest = join(directory, 'streamkit-update.json');
const signing = mode === 'sign';
assert(signing || mode === 'publish');
const source = signing ? readFileSync('lib/app_version.dart', 'utf8') : null;
const previous = signing ? null : JSON.parse(readFileSync(manifest, 'utf8'));
const version = signing ? source.match(/appDisplayVersion\s*=\s*"([^"]+)"/)[1] : previous.latestVersion;
const build = signing ? Number(source.match(/appBuildNumber\s*=\s*(\d+);/)[1]) : previous.latestBuildNumber;
assert.equal(version, tag);
assert(/^\d+(\.\d+){1,3}$/.test(version));
assert(Number.isSafeInteger(build) && build > 0);
const name = 'StreamKit_' + version + '_Setup.exe';
const releases = 'https://github.com/mentegago/streamkit/releases';
const url = signing
  ? process.env.STREAMKIT_DOWNLOAD_URL || releases + '/download/' + version + '/' + name
  : previous.downloadUrl;
const parsed = new URL(url);
assert(parsed.protocol === 'https:' && !parsed.username && !parsed.password);
const installer = readFileSync(join(directory, name));
const size = installer.length;
assert(size > 0 && size <= 512 * 1024 * 1024);
const sha256 = createHash('sha256').update(installer).digest('hex');
const message = Buffer.from(JSON.stringify(['streamkit-windows-v1', build, version, url, size, sha256]));
const signature = signing ? sign(null, message, createPrivateKey(process.env.STREAMKIT_SIGNING_KEY)).toString('base64')
                          : previous.signature;
assert(verify(null, message, publicKey, Buffer.from(signature, 'base64')), 'Release signature mismatch');
const fields = {
  latestVersion: version, latestBuildNumber: build, downloadUrl: url, fileSize: size,
  sha256, signature,
};
if (signing) {
  writeFileSync(manifest, JSON.stringify(fields, null, 2) + '\n');
} else {
  assert.deepEqual(previous, fields);
  const data = JSON.parse(readFileSync(config, 'utf8'));
  const current = data.windows.release;
  assert(current === null || build > current.latestBuildNumber ||
    (build === current.latestBuildNumber && current.sha256 === sha256 && current.latestVersion === version),
    'Refusing to replace a newer or conflicting build');
  data.windows.release = {...fields, releaseNotesUrl: releases + '/tag/' + version};
  writeFileSync(config, JSON.stringify(data, null, 2) + '\n');
}
