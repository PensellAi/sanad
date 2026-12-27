// تشغيل: npm i && npm test   (يحتاج Java 25 أو أحدث)
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment as init, assertFails as no, assertSucceeds as yes } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, deleteDoc, updateDoc, writeBatch, serverTimestamp as now, Timestamp, collection, getDocs, query, where } from 'firebase/firestore';
const env = await init({ projectId: 'demo-sanad', firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: '127.0.0.1', port: 8080 } });
const db = (uid, verified = true) => env.authenticatedContext(uid, { email: uid + '@t.test', email_verified: verified }).firestore();
const anon = env.unauthenticatedContext().firestore();
const month = new Date().toISOString().slice(0, 7), B = (d, u, m = month) => doc(d, 'leaderboards_v2', m, 'users', u);
const prof = u => ({ email: u + '@t.test', stats: {}, updatedAt: now() });
const first = { username: 'x', monthlyPoints: 1, completedWirds: 0, verifiedReferrals: 0, wirdsToday: 0, lastOpenAt: now() };
const admin = f => env.withSecurityRulesDisabled(c => f(c.firestore()));
let pass = 0, fail = 0;
const t = async (n, f) => { try { await env.clearFirestore(); await f(); pass++; } catch (e) { fail++; console.log('FAIL', n, e.message); } };
const a = db('a'), b = db('b'), ago = ms => Timestamp.fromMillis(Date.now() - ms);

await t('profile is private', async () => { await yes(setDoc(doc(a, 'users/a'), prof('a'))); await yes(getDoc(doc(a, 'users/a'))); await no(getDoc(doc(b, 'users/a'))); await no(getDoc(doc(anon, 'users/a'))); await no(setDoc(doc(b, 'users/a'), prof('b'))); await no(getDocs(collection(b, 'users'))); });
await t('shared demo doc and old board closed', async () => { await no(setDoc(doc(anon, 'users/local_demo_user'), { plan: {} })); await no(setDoc(doc(a, 'leaderboards', month, 'users', 'a'), { monthlyPoints: 9 })); });
await t('first open', async () => { await no(setDoc(B(a, 'a'), { ...first, monthlyPoints: 9999 })); await no(setDoc(B(b, 'a'), first)); await no(setDoc(B(a, 'a', '2020-01'), first)); await no(setDoc(B(anon, 'a'), first)); await yes(setDoc(B(a, 'a'), first)); });
await t('no free points', async () => { await setDoc(B(a, 'a'), first); await no(updateDoc(B(a, 'a'), { monthlyPoints: 500 })); await no(updateDoc(B(a, 'a'), { monthlyPoints: 2, lastOpenAt: now() })); await no(updateDoc(B(a, 'a'), { monthlyPoints: 11, verifiedReferrals: 1, lastClaim: 'ghost' })); await no(updateDoc(B(b, 'a'), { username: 'h' })); await yes(updateDoc(B(a, 'a'), { username: 'new' })); });
await t('daily open next day', async () => { await admin(d => setDoc(B(d, 'a'), { ...first, lastOpenAt: ago(864e5) })); await yes(updateDoc(B(a, 'a'), { monthlyPoints: 2, lastOpenAt: now() })); });
const w = (p, c, k) => ({ monthlyPoints: p, completedWirds: c, wirdsToday: k, lastWirdAt: now() });
await t('wird once then throttled', async () => { await setDoc(B(a, 'a'), first); await no(updateDoc(B(a, 'a'), w(3, 2, 1))); await yes(updateDoc(B(a, 'a'), w(2, 1, 1))); await no(updateDoc(B(a, 'a'), w(3, 2, 2))); });
await t('wird daily cap', async () => { const s = n => admin(d => setDoc(B(d, 'a'), { ...first, monthlyPoints: 20, completedWirds: n, wirdsToday: n, lastWirdAt: ago(31e3) })); await s(49); await no(updateDoc(B(a, 'a'), w(22, 51, 51))); await yes(updateDoc(B(a, 'a'), w(21, 50, 50))); await s(50); await no(updateDoc(B(a, 'a'), w(21, 51, 51))); });
await t('waiting wirds together', async () => { await setDoc(B(a, 'a'), first); await no(updateDoc(B(a, 'a'), w(12, 11, 11))); await no(updateDoc(B(a, 'a'), w(10, 5, 5))); await no(updateDoc(B(a, 'a'), w(1, 0, 0))); await yes(updateDoc(B(a, 'a'), w(6, 5, 5))); await no(updateDoc(B(a, 'a'), w(7, 6, 6))); });
const q = (p, k) => ({ monthlyPoints: p, quizzesToday: k, lastQuizAt: now() });
await t('quiz +3, three a day', async () => {
  await setDoc(B(a, 'a'), first); await no(updateDoc(B(a, 'a'), q(5, 1))); await no(updateDoc(B(a, 'a'), q(4, 0))); await no(updateDoc(B(b, 'a'), q(4, 1))); await no(updateDoc(B(a, 'a'), { ...q(4, 1), completedWirds: 9 }));
  await yes(updateDoc(B(a, 'a'), q(4, 1))); await no(updateDoc(B(a, 'a'), q(7, 2)));
  const s = (n, ms) => admin(d => setDoc(B(d, 'a'), { ...first, monthlyPoints: 10, quizzesToday: n, lastQuizAt: ago(ms) }));
  await s(2, 31e3); await yes(updateDoc(B(a, 'a'), q(13, 3))); await s(3, 31e3); await no(updateDoc(B(a, 'a'), q(13, 4))); await s(3, 864e5); await yes(updateDoc(B(a, 'a'), q(13, 1)));
});
await t('ref code ownership', async () => { await yes(setDoc(doc(a, 'ref_codes/SANAD-AAAA'), { uid: 'a' })); await no(setDoc(doc(b, 'ref_codes/SANAD-AAAA'), { uid: 'b' })); await no(setDoc(doc(b, 'ref_codes/SANAD-BBBB'), { uid: 'a' })); await yes(getDoc(doc(b, 'ref_codes/SANAD-AAAA'))); await no(getDocs(collection(b, 'ref_codes'))); });
const claim = (d, u, by, extra = {}) => { const x = writeBatch(d); x.set(doc(d, 'users', u), prof(u)); x.set(doc(d, 'referral_claims', u), { inviterUid: by, credited: false, claimedAt: now(), ...extra }); return x.commit(); };
const credit = (d, u, id, p, r) => { const x = writeBatch(d); x.update(doc(d, 'referral_claims', id), { credited: true }); x.update(B(d, u), { monthlyPoints: p, verifiedReferrals: r, lastClaim: id }); return x.commit(); };
await t('referral pays once', async () => { await setDoc(B(a, 'a'), first); await yes(claim(b, 'b', 'a')); await yes(getDocs(query(collection(a, 'referral_claims'), where('inviterUid', '==', 'a'), where('credited', '==', false)))); await no(updateDoc(doc(a, 'referral_claims/b'), { credited: true })); await no(updateDoc(B(a, 'a'), { monthlyPoints: 11, verifiedReferrals: 1, lastClaim: 'b' })); await yes(credit(a, 'a', 'b', 11, 1)); await no(credit(a, 'a', 'b', 21, 2)); });
await t('referral abuse', async () => { await no(claim(a, 'a', 'a')); await no(claim(db('c', false), 'c', 'a')); await no(claim(b, 'b', 'a', { credited: true })); await setDoc(doc(b, 'users/b'), prof('b')); await no(claim(b, 'b', 'a')); await setDoc(B(b, 'b'), first); await claim(db('d'), 'd', 'a'); await no(credit(b, 'b', 'd', 11, 1)); });
await t('two claims cannot share one credit', async () => { await setDoc(B(a, 'a'), first); await claim(b, 'b', 'a'); await claim(db('d'), 'd', 'a'); const x = writeBatch(a); x.update(doc(a, 'referral_claims/b'), { credited: true }); x.update(doc(a, 'referral_claims/d'), { credited: true }); x.update(B(a, 'a'), { monthlyPoints: 21, verifiedReferrals: 2, lastClaim: 'd' }); await no(x.commit()); });
await t('account deletion: own data only', async () => {
  await admin(async d => { await setDoc(doc(d, 'leaderboards', month, 'users', 'a'), { username: 'x' }); await setDoc(B(d, 'a', '2020-01'), first); });
  await setDoc(B(a, 'a'), first); await setDoc(doc(a, 'users/a'), prof('a')); await setDoc(doc(a, 'ref_codes/SANAD-AAAA'), { uid: 'a' }); await setDoc(doc(b, 'ref_codes/SANAD-BBBB'), { uid: 'b' });
  const old = d => doc(d, 'leaderboards', month, 'users', 'a'), all = d => [B(d, 'a'), B(d, 'a', '2020-01'), old(d), doc(d, 'users/a'), doc(d, 'ref_codes/SANAD-AAAA')];
  for (const r of [...all(b), ...all(anon)]) await no(deleteDoc(r));
  await no(getDocs(collection(a, 'ref_codes'))); await no(getDocs(query(collection(b, 'ref_codes'), where('uid', '==', 'a'))));
  const mine = await yes(getDocs(query(collection(a, 'ref_codes'), where('uid', '==', 'a')))); if (mine.size !== 1) throw Error('codes ' + mine.size);
  const x = writeBatch(a); all(a).forEach(r => x.delete(r)); x.delete(B(a, 'a', '2026-02')); await yes(x.commit());
});
await t('invite proof survives deletion', async () => { await claim(b, 'b', 'a'); await no(deleteDoc(doc(b, 'referral_claims/b'))); await deleteDoc(doc(b, 'users/b')); await no(claim(b, 'b', 'a')); });
const push = (uid, extra = {}) => ({ uid, agenda: '1:remind:0', nextAt: Timestamp.now(), updatedAt: now(), ...extra });
await t('push tokens: own device only', async () => {
  const ref = d => doc(d, 'push_tokens/tok:1');
  await no(setDoc(ref(anon), push('a'))); await no(setDoc(ref(b), push('a'))); await no(setDoc(ref(a), push('a', { title: 'x' }))); await no(setDoc(ref(a), push('a', { agenda: 'x'.repeat(3001) }))); await no(setDoc(ref(a), push('a', { nextAt: 5 })));
  await yes(setDoc(ref(a), push('a'))); await yes(setDoc(ref(a), push('a', { agenda: '', nextAt: null }))); await yes(getDocs(query(collection(a, 'push_tokens'), where('uid', '==', 'a'))));
  await no(getDoc(ref(b))); await no(getDocs(collection(a, 'push_tokens'))); await no(deleteDoc(ref(b))); await yes(deleteDoc(ref(a)));
});
await t('only the owner writes to everyone', async () => {
  const as = (email, email_verified) => env.authenticatedContext('o', { email, email_verified }).firestore(), mail = 'sanadquranapp@gmail.com', owner = as(mail, true);
  const m = (extra = {}) => ({ title: 'عنوان', body: 'رسالة', sent: false, createdAt: now(), ...extra }), ref = (d, id = '1') => doc(d, 'broadcasts', id);
  for (const d of [anon, a, as(mail, false), as('x' + mail, true)]) { await no(setDoc(ref(d), m())); await no(getDocs(collection(d, 'broadcasts'))); }
  await no(setDoc(ref(owner), m({ title: '' }))); await no(setDoc(ref(owner), m({ body: 'x'.repeat(301) }))); await no(setDoc(ref(owner), m({ sent: true }))); await no(setDoc(ref(owner), m({ result: 'x' })));
  await yes(setDoc(ref(owner), m())); await yes(getDocs(collection(owner, 'broadcasts'))); await no(updateDoc(ref(owner), { body: 'y' })); await no(deleteDoc(ref(owner)));
});
console.log(`rules: ${pass} passed, ${fail} failed`); await env.cleanup(); process.exit(fail ? 1 : 0);
