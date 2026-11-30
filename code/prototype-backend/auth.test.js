// Stubs Google's tokeninfo endpoint to check the audience/domain gates, which
// cannot be reached with an invalid token (Google rejects it before we look).
const { verifyGoogleAccessToken } = require('./auth');

const OURS = '816885099598-3r8gngraicf0s2b4ema91grjvlf25b23.apps.googleusercontent.com';

function stub(payload) {
  global.fetch = async () => ({ ok: true, status: 200, json: async () => payload });
}

const cases = [
  ['token issued to ANOTHER app (substitution attack)',
    { aud: '999-evil.apps.googleusercontent.com', email: 'victim@thapar.edu', email_verified: 'true' }, 'reject'],
  ['our app, but a gmail.com user',
    { aud: OURS, email: 'randomguy@gmail.com', email_verified: 'true' }, 'reject'],
  ['our app, thapar email, but UNVERIFIED',
    { aud: OURS, email: 'someone@thapar.edu', email_verified: 'false' }, 'reject'],
  ['our app, no email shared',
    { aud: OURS, email_verified: 'true' }, 'reject'],
  ['our app, verified thapar email (the real case)',
    { aud: OURS, email: 'Student_BE24@Thapar.edu', email_verified: 'true', name: 'A Student', sub: '123' }, 'accept'],
];

(async () => {
  let pass = 0;
  for (const [label, payload, expected] of cases) {
    stub(payload);
    let got, detail = '';
    try {
      const id = await verifyGoogleAccessToken('stub-token');
      got = 'accept';
      detail = `-> email=${id.email} name=${id.name}`;
    } catch (e) {
      got = 'reject';
      detail = `-> ${e.status} ${e.message}`;
    }
    const ok = got === expected;
    if (ok) pass++;
    console.log(`${ok ? 'PASS' : 'FAIL'}  ${label}\n        expected ${expected}, got ${got} ${detail}`);
  }
  console.log(`\n${pass}/${cases.length} passed`);
  process.exit(pass === cases.length ? 0 : 1);
})();
