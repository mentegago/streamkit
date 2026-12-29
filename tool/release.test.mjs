import { generateKeyPairSync } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import assert from 'node:assert/strict';
import test from 'node:test';

test('published installer must match the signed build; preserve config', t => {
  const dir = mkdtempSync(join(tmpdir(), 'streamkit-release-'));
  t.after(() => rmSync(dir, {recursive: true, force: true}));
  const {privateKey, publicKey} = generateKeyPairSync('ed25519');
  const env = {
    ...process.env,
    STREAMKIT_DOWNLOAD_URL: 'https://downloads.example.org/app.exe?platform=windows',
    STREAMKIT_SIGNING_KEY: privateKey.export({format: 'pem', type:'pkcs8'}),
    STREAMKIT_UPDATE_KEY: Buffer.from(publicKey.export({format:'jwk'}).x, 'base64url').toString('base64'),
  };
  const version = readFileSync('lib/app_version.dart','utf8').match(/appDisplayVersion\s*=\s*"([^"]+)"/)[1];
  const config = join(dir,'app.json');
  const installer = join(dir,'StreamKit_' + version + '_Setup.exe');
  const run = mode => execFileSync(process.execPath,
    ['tool/release.mjs',mode,dir,version,config],{env,stdio:'pipe'});
  writeFileSync(config, JSON.stringify({windows:{release:null,betaAnnouncement:'keep'},linux:{}}));
  writeFileSync(installer, 'original');
  run('sign');
  delete env.STREAMKIT_DOWNLOAD_URL;
  writeFileSync(installer, 'modified');
  assert.throws(()=>run('publish'));
  writeFileSync(installer, 'original');
  run('publish');
  const result = JSON.parse(readFileSync(config,'utf8'));
  assert.equal(result.windows.betaAnnouncement,'keep');
  assert.deepEqual(result.linux,{});
  const release = result.windows.release;
  assert.deepEqual(Object.keys(release).sort(), [
    'downloadUrl','fileSize','latestBuildNumber','latestVersion','releaseNotesUrl','sha256','signature',
  ]);
  assert.equal(release.latestVersion,version);
  const packageBuild = readFileSync('pubspec.yaml', 'utf8').match(/^version:\s*[\d.]+\+(\d+)$/m);
  assert.ok(packageBuild, 'Specify a numeric build in pubspec.yaml');
  assert.equal(release.latestBuildNumber, Number(packageBuild[1]), 'Flutter and updater builds must match');
  assert.equal(release.downloadUrl,'https://downloads.example.org/app.exe?platform=windows');
  assert(release.releaseNotesUrl.endsWith('/tag/' + version));
  assert.equal(release.sha256.length,64);
  release.latestBuildNumber++;
  writeFileSync(config, JSON.stringify(result));
  assert.throws(()=>run('publish'));
});
