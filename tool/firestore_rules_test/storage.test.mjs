// Kiểm tra storage.rules trên Storage emulator (cần Java và Firebase CLI).
//   firebase emulators:exec --only firestore,storage --project demo-rules-check "npm run check --prefix tool/firestore_rules_test"
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { ref, uploadBytes, getBytes, deleteObject } from 'firebase/storage';

const rules = readFileSync(new URL('../../storage.rules', import.meta.url), 'utf8');
const env = await initializeTestEnvironment({
  projectId: 'demo-rules-check',
  storage: { rules, host: '127.0.0.1', port: 9199 },
});

const alice = env.authenticatedContext('alice').storage();
const bob = env.authenticatedContext('bob').storage();
const anon = env.unauthenticatedContext().storage();
const path = 'users/alice/tasks/t1/bao-cao.pdf';
const small = new Uint8Array(10);
const MB = 1024 * 1024;

const results = [];
async function check(name, fn, expectOk) {
  try {
    await fn();
    results.push([name, expectOk ? 'PASS' : 'FAIL (đáng lẽ bị chặn)']);
  } catch (e) {
    const denied = e.code === 'storage/unauthorized';
    results.push([name, !expectOk && denied ? 'PASS' : `FAIL: ${e.code ?? e}`]);
  }
}

await env.clearStorage();
await check('chủ tài khoản tải tệp lên', () => uploadBytes(ref(alice, path), small), true);
await check('chủ tài khoản đọc tệp của mình', () => getBytes(ref(alice, path)), true);
await check('người khác không đọc được', () => getBytes(ref(bob, path)), false);
await check('người khác không ghi đè được', () => uploadBytes(ref(bob, path), small), false);
await check('người khác không xóa được', () => deleteObject(ref(bob, path)), false);
await check('khách không đọc được', () => getBytes(ref(anon, path)), false);
await check('khách không tải lên được', () => uploadBytes(ref(anon, path), small), false);
await check('tệp đúng 25 MB được nhận', () => uploadBytes(ref(alice, 'users/alice/tasks/t1/du.bin'), new Uint8Array(25 * MB)), true);
await check('tệp quá 25 MB bị chặn', () => uploadBytes(ref(alice, 'users/alice/tasks/t1/qua.bin'), new Uint8Array(25 * MB + 1)), false);
await check('đường dẫn ngoài thư mục công việc bị chặn', () => uploadBytes(ref(alice, 'users/alice/khac.bin'), small), false);
await check('chủ tài khoản xóa tệp của mình', () => deleteObject(ref(alice, path)), true);

for (const [name, result] of results) console.log(`${result}  ${name}`);
const failed = results.filter(([, result]) => result !== 'PASS').length;
console.log(`\n${results.length - failed}/${results.length} đạt`);
await env.cleanup();
process.exit(failed ? 1 : 0);
