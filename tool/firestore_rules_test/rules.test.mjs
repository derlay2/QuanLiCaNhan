// Kiểm tra firestore.rules trên Firestore emulator (cần Java và Firebase CLI).
//   npm install --prefix tool/firestore_rules_test
//   firebase emulators:exec --only firestore,storage --project demo-rules-check "npm run check --prefix tool/firestore_rules_test"
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, deleteDoc, getDoc } from 'firebase/firestore';

const rules = readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8');
const env = await initializeTestEnvironment({
  projectId: 'demo-rules-check',
  firestore: { rules, host: '127.0.0.1', port: 8080 },
});

const alice = env.authenticatedContext('alice').firestore();
const bob = env.authenticatedContext('bob').firestore();
const anon = env.unauthenticatedContext().firestore();
const taskRef = (db, id = 't1', uid = 'alice') => doc(db, 'users', uid, 'tasks', id);

const results = [];
async function check(name, fn, expectOk) {
  try {
    await fn();
    results.push([name, expectOk ? 'PASS' : 'FAIL (đáng lẽ bị chặn)']);
  } catch (e) {
    results.push([name, expectOk ? 'FAIL (đáng lẽ được ghi): ' + e.code : 'PASS']);
  }
}

await env.clearFirestore();
// Dữ liệu đã có trên máy chủ, ghi bằng quyền quản trị để bỏ qua rules.
await env.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), 'users', 'alice', 'tasks', 't1'), { title: 'Bản 9h', updatedAt: 9000, deleted: false });
});

await check('chủ tài khoản ghi bản mới hơn (10000)', () => setDoc(taskRef(alice), { title: 'Sửa 10h', updatedAt: 10000, deleted: false }), true);
await check('bản cũ 8000 ghi đè bản mới 10000 bị chặn', () => setDoc(taskRef(alice), { title: 'Bản 8h', updatedAt: 8000, deleted: false }), false);
await check('bản cùng thời điểm 10000 được ghi lại', () => setDoc(taskRef(alice), { title: 'Bản 10h lặp', updatedAt: 10000, deleted: false }), true);
await check('thiếu updatedAt bị chặn', () => setDoc(taskRef(alice), { title: 'Không có mốc', deleted: false }), false);
await check('updatedAt không phải số bị chặn', () => setDoc(taskRef(alice), { title: 'Mốc chữ', updatedAt: 'hôm qua', deleted: false }), false);
await check('tạo mới bản ghi (chưa có trên máy chủ) được phép', () => setDoc(taskRef(alice, 't2'), { title: 'Mới', updatedAt: 1, deleted: false }), true);
await check('tombstone bản mới hơn được phép', () => setDoc(taskRef(alice), { deleted: true, updatedAt: 11000 }), true);
await check('tombstone bản cũ hơn (xóa lệnh cũ) bị chặn', () => setDoc(taskRef(alice), { deleted: true, updatedAt: 5000 }), false);
await check('người khác không ghi được vào tài khoản alice', () => setDoc(taskRef(bob, 't1', 'alice'), { title: 'x', updatedAt: 99999, deleted: false }), false);
await check('khách chưa đăng nhập không đọc được', () => getDoc(taskRef(anon)), false);
await check('chủ tài khoản đọc được dữ liệu của mình', () => getDoc(taskRef(alice)), true);
await check('collection ngoài danh sách bị chặn', () => setDoc(doc(alice, 'users', 'alice', 'secret', 's1'), { updatedAt: 1 }), false);
await check('chủ tài khoản xóa được tài liệu', () => deleteDoc(taskRef(alice, 't2')), true);

const now = Date.now();
const DAY = 86400000;
await check('mốc đúng giờ hiện tại được ghi', () => setDoc(taskRef(alice, 'n1'), { title: 'x', updatedAt: now, deleted: false }), true);
await check('đồng hồ nhanh 2 phút được ghi', () => setDoc(taskRef(alice, 'n2'), { title: 'x', updatedAt: now + 120000, deleted: false }), true);
await check('đồng hồ nhanh 1 giờ bị chặn', () => setDoc(taskRef(alice, 'n3'), { title: 'x', updatedAt: now + 3600000, deleted: false }), false);
await check('tombstone ở năm 2099 bị chặn', () => setDoc(taskRef(alice, 'n1'), { deleted: true, updatedAt: now + 73 * 365 * DAY }), false);
await env.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), 'users', 'alice', 'expenses', 'bad'), { updatedAt: now + 400 * DAY, deleted: false });
});
await check('bản lỡ mang mốc tương lai sửa lại được', () => setDoc(doc(alice, 'users', 'alice', 'expenses', 'bad'), { updatedAt: now, deleted: false }), true);

await env.cleanup();
for (const [name, status] of results) console.log(status.padEnd(12), name);
const failed = results.filter(([, s]) => s.startsWith('FAIL')).length;
console.log(failed === 0 ? 'TẤT CẢ ĐẠT' : `${failed} ca không đạt`);
process.exit(failed === 0 ? 0 : 1);
