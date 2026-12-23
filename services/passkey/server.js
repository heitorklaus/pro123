// taos-passkey — login por rosto / digital do TAOS CRM.
//   • Web (notebook): passkeys (WebAuthn) — Windows Hello, Face ID, Touch ID, Android.
//   • App (celular): chave do aparelho, liberada pelo Face ID / biometria do celular.
// No fim, devolve um "custom token" do Firebase e o app entra normalmente.
//
// Variáveis de ambiente (Easypanel › taos-passkey › Ambiente):
//   FIREBASE_SERVICE_ACCOUNT_JSON  mesma conta de serviço do taos-monitoring (JSON inteiro)
//   PASSKEY_ALLOWED_ORIGINS        endereços do painel, separados por vírgula
//                                  ex.: https://app.taoscrm.com.br,https://taos-crm.fpcvyb.easypanel.host
//                                  (localhost já é aceito para testes)
//   PASSKEY_RP_NAME                opcional: nome que aparece no aviso do aparelho (padrão "TAOS CRM")
//   PORT                           opcional (padrão 3000)
'use strict';

const http = require('http');
const crypto = require('crypto');
const admin = require('firebase-admin');
const {
  generateRegistrationOptions,
  verifyRegistrationResponse,
  generateAuthenticationOptions,
  verifyAuthenticationResponse,
} = require('@simplewebauthn/server');
const { isoBase64URL } = require('@simplewebauthn/server/helpers');

const PORT = Number(process.env.PORT || 3000);
const RP_NAME = process.env.PASSKEY_RP_NAME || 'TAOS CRM';
const ALLOWED = (process.env.PASSKEY_ALLOWED_ORIGINS || '')
  .split(',')
  .map((s) => s.trim().replace(/\/+$/, ''))
  .filter(Boolean);
const CHALLENGE_TTL_MS = 5 * 60 * 1000;
const MAX_BODY = 64 * 1024;

const COL_PASSKEYS = 'auth_passkeys';
const COL_DEVICES = 'auth_devices';
const COL_CHALLENGES = 'auth_challenges';

const startedAt = new Date();
let db = null;
let firebaseError = '';

try {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '';
  if (!raw.trim()) throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON não definida');
  const sa = JSON.parse(raw);
  admin.initializeApp({ credential: admin.credential.cert(sa) });
  db = admin.firestore();
  console.log(`✅ [taos-passkey] Firebase conectado (projeto ${sa.project_id}).`);
} catch (e) {
  firebaseError = e.message;
  console.error('❌ [taos-passkey] Firebase:', e.message);
}

// ───────────────────────── utilidades ─────────────────────────

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function isLocalOrigin(origin) {
  try {
    const u = new URL(origin);
    return u.hostname === 'localhost' || u.hostname === '127.0.0.1';
  } catch (_) {
    return false;
  }
}

function isAllowedOrigin(origin) {
  if (!origin) return false;
  return isLocalOrigin(origin) || ALLOWED.includes(origin.replace(/\/+$/, ''));
}

/** O "rpID" da passkey é o domínio do painel que fez o pedido. */
function rpFromOrigin(origin) {
  if (!isAllowedOrigin(origin)) {
    throw new HttpError(403, 'Endereço do painel não autorizado para login por rosto.');
  }
  return { origin: origin.replace(/\/+$/, ''), rpID: new URL(origin).hostname };
}

function sha256(text) {
  return crypto.createHash('sha256').update(text).digest('hex');
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) {
        reject(new HttpError(413, 'Pedido grande demais.'));
        req.destroy();
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => {
      if (!chunks.length) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch (_) {
        reject(new HttpError(400, 'JSON inválido.'));
      }
    });
    req.on('error', reject);
  });
}

async function requireUser(req) {
  const h = req.headers.authorization || '';
  const m = h.match(/^Bearer\s+(.+)$/i);
  if (!m) throw new HttpError(401, 'Faça login primeiro.');
  try {
    return await admin.auth().verifyIdToken(m[1]);
  } catch (_) {
    throw new HttpError(401, 'Sessão expirada. Entre de novo.');
  }
}

/** Só libera usuário ativo. */
async function assertActive(uid) {
  const snap = await db.collection('users').doc(uid).get();
  const status = snap.exists ? String(snap.get('status') || 'active') : 'active';
  if (['inactive', 'blocked', 'suspended', 'deleted'].includes(status)) {
    throw new HttpError(403, 'Sua conta está inativa ou bloqueada. Fale com o suporte.');
  }
}

async function saveChallenge(data) {
  const ref = db.collection(COL_CHALLENGES).doc();
  await ref.set({ ...data, expiresAt: Date.now() + CHALLENGE_TTL_MS });
  return ref.id;
}

/** Lê e apaga o desafio (uso único). */
async function takeChallenge(id, type) {
  if (!id || typeof id !== 'string') throw new HttpError(400, 'Desafio ausente.');
  const ref = db.collection(COL_CHALLENGES).doc(id);
  const data = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return null;
    tx.delete(ref);
    return snap.data();
  });
  if (!data || data.type !== type) throw new HttpError(400, 'Desafio inválido. Tente de novo.');
  if (Date.now() > data.expiresAt) throw new HttpError(400, 'Tempo esgotado. Tente de novo.');
  return data;
}

function cleanName(v, fallback) {
  const s = String(v || '').trim().slice(0, 60);
  return s || fallback;
}

// ───────────────────────── passkeys (web) ─────────────────────────

async function passkeyRegisterOptions(req, body) {
  const user = await requireUser(req);
  const { rpID, origin } = rpFromOrigin(req.headers.origin);
  const existing = await db.collection(COL_PASSKEYS).where('uid', '==', user.uid).get();
  const options = await generateRegistrationOptions({
    rpName: RP_NAME,
    rpID,
    userID: user.uid,
    userName: user.email || user.uid,
    userDisplayName: user.name || user.email || 'Usuário TAOS',
    attestationType: 'none',
    authenticatorSelection: {
      authenticatorAttachment: 'platform',
      residentKey: 'required',
      userVerification: 'required',
    },
    excludeCredentials: existing.docs
      .filter((d) => d.get('rpID') === rpID)
      .map((d) => ({
        id: isoBase64URL.toBuffer(d.id),
        type: 'public-key',
        transports: d.get('transports') || undefined,
      })),
  });
  const challengeId = await saveChallenge({
    type: 'register',
    uid: user.uid,
    challenge: options.challenge,
    rpID,
    origin,
    deviceName: cleanName(body.deviceName, 'Este aparelho'),
  });
  return { challengeId, options };
}

async function passkeyRegisterVerify(req, body) {
  const user = await requireUser(req);
  const ch = await takeChallenge(body.challengeId, 'register');
  if (ch.uid !== user.uid) throw new HttpError(403, 'Desafio de outro usuário.');
  let result;
  try {
    result = await verifyRegistrationResponse({
      response: body.response,
      expectedChallenge: ch.challenge,
      expectedOrigin: ch.origin,
      expectedRPID: ch.rpID,
      requireUserVerification: true,
    });
  } catch (e) {
    throw new HttpError(400, `Não foi possível confirmar o rosto: ${e.message}`);
  }
  if (!result.verified || !result.registrationInfo) {
    throw new HttpError(400, 'Cadastro do rosto não confirmado.');
  }
  const info = result.registrationInfo;
  const id = isoBase64URL.fromBuffer(info.credentialID);
  await db.collection(COL_PASSKEYS).doc(id).set({
    uid: user.uid,
    email: user.email || '',
    publicKey: isoBase64URL.fromBuffer(info.credentialPublicKey),
    counter: info.counter || 0,
    transports: (body.response && body.response.response && body.response.response.transports) || [],
    rpID: ch.rpID,
    deviceName: ch.deviceName,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    lastUsedAt: null,
  });
  return { ok: true, id };
}

async function passkeyLoginOptions(req) {
  const { rpID, origin } = rpFromOrigin(req.headers.origin);
  // Sem lista de credenciais: o próprio aparelho mostra as contas salvas.
  const options = await generateAuthenticationOptions({
    rpID,
    userVerification: 'required',
  });
  const challengeId = await saveChallenge({
    type: 'login',
    challenge: options.challenge,
    rpID,
    origin,
  });
  return { challengeId, options };
}

async function passkeyLoginVerify(req, body) {
  const ch = await takeChallenge(body.challengeId, 'login');
  const response = body.response || {};
  const id = String(response.id || '');
  if (!id) throw new HttpError(400, 'Resposta do aparelho ausente.');
  const ref = db.collection(COL_PASSKEYS).doc(id);
  const snap = await ref.get();
  if (!snap.exists || snap.get('rpID') !== ch.rpID) {
    throw new HttpError(404, 'Este rosto não está cadastrado. Entre com a senha e ative o login por rosto.');
  }
  const pk = snap.data();
  let result;
  try {
    result = await verifyAuthenticationResponse({
      response,
      expectedChallenge: ch.challenge,
      expectedOrigin: ch.origin,
      expectedRPID: ch.rpID,
      requireUserVerification: true,
      authenticator: {
        credentialID: isoBase64URL.toBuffer(id),
        credentialPublicKey: isoBase64URL.toBuffer(pk.publicKey),
        counter: pk.counter || 0,
        transports: pk.transports || undefined,
      },
    });
  } catch (e) {
    throw new HttpError(401, `Rosto não confirmado: ${e.message}`);
  }
  if (!result.verified) throw new HttpError(401, 'Rosto não confirmado.');
  await assertActive(pk.uid);
  await ref.update({
    counter: result.authenticationInfo.newCounter,
    lastUsedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  const token = await admin.auth().createCustomToken(pk.uid, { loginMethod: 'passkey' });
  return { token };
}

// ───────────────────────── chave do aparelho (app) ─────────────────────────

async function deviceEnroll(req, body) {
  const user = await requireUser(req);
  const secret = crypto.randomBytes(32).toString('base64url');
  const ref = db.collection(COL_DEVICES).doc();
  await ref.set({
    uid: user.uid,
    email: user.email || '',
    secretHash: sha256(secret),
    deviceName: cleanName(body.deviceName, 'Celular'),
    platform: cleanName(body.platform, 'app'),
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    lastUsedAt: null,
  });
  return { deviceId: ref.id, secret };
}

async function deviceLogin(_req, body) {
  const deviceId = String(body.deviceId || '');
  const secret = String(body.secret || '');
  if (!deviceId || !secret) throw new HttpError(400, 'Aparelho não informado.');
  const ref = db.collection(COL_DEVICES).doc(deviceId);
  const snap = await ref.get();
  const stored = snap.exists ? String(snap.get('secretHash') || '') : '';
  const ok =
    stored.length === 64 &&
    crypto.timingSafeEqual(Buffer.from(sha256(secret)), Buffer.from(stored));
  if (!ok) throw new HttpError(401, 'Login por rosto deste aparelho foi desativado. Entre com a senha.');
  const uid = snap.get('uid');
  await assertActive(uid);
  await ref.update({ lastUsedAt: admin.firestore.FieldValue.serverTimestamp() });
  const token = await admin.auth().createCustomToken(uid, { loginMethod: 'device_biometric' });
  return { token };
}

// ───────────────────────── listar / remover ─────────────────────────

async function listMine(req) {
  const user = await requireUser(req);
  const [pks, devs] = await Promise.all([
    db.collection(COL_PASSKEYS).where('uid', '==', user.uid).get(),
    db.collection(COL_DEVICES).where('uid', '==', user.uid).get(),
  ]);
  const ts = (v) => (v && v.toDate ? v.toDate().toISOString() : null);
  return {
    passkeys: pks.docs.map((d) => ({
      id: d.id,
      deviceName: d.get('deviceName'),
      rpID: d.get('rpID'),
      createdAt: ts(d.get('createdAt')),
      lastUsedAt: ts(d.get('lastUsedAt')),
    })),
    devices: devs.docs.map((d) => ({
      id: d.id,
      deviceName: d.get('deviceName'),
      platform: d.get('platform'),
      createdAt: ts(d.get('createdAt')),
      lastUsedAt: ts(d.get('lastUsedAt')),
    })),
  };
}

async function removeMine(req, body) {
  const user = await requireUser(req);
  const kind = body.kind === 'device' ? COL_DEVICES : COL_PASSKEYS;
  const id = String(body.id || '');
  if (!id) throw new HttpError(400, 'Informe o item.');
  const ref = db.collection(kind).doc(id);
  const snap = await ref.get();
  if (!snap.exists) return { ok: true };
  if (snap.get('uid') !== user.uid) throw new HttpError(403, 'Este item é de outro usuário.');
  await ref.delete();
  return { ok: true };
}

// ───────────────────────── servidor HTTP ─────────────────────────

const routes = {
  'POST /passkey/register/options': passkeyRegisterOptions,
  'POST /passkey/register/verify': passkeyRegisterVerify,
  'POST /passkey/login/options': passkeyLoginOptions,
  'POST /passkey/login/verify': passkeyLoginVerify,
  'POST /device/enroll': deviceEnroll,
  'POST /device/login': deviceLogin,
  'GET /mine': listMine,
  'POST /mine/remove': removeMine,
};

function send(res, status, data, origin) {
  const headers = { 'Content-Type': 'application/json; charset=utf-8' };
  // App do celular não manda Origin; navegador só recebe CORS se o endereço for autorizado.
  if (origin && isAllowedOrigin(origin)) {
    headers['Access-Control-Allow-Origin'] = origin;
    headers['Vary'] = 'Origin';
  }
  res.writeHead(status, headers);
  res.end(JSON.stringify(data));
}

http
  .createServer(async (req, res) => {
    const origin = req.headers.origin;
    const path = (req.url || '/').split('?')[0];

    if (req.method === 'OPTIONS') {
      const headers = { 'Access-Control-Max-Age': '600' };
      if (isAllowedOrigin(origin)) {
        headers['Access-Control-Allow-Origin'] = origin;
        headers['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS';
        headers['Access-Control-Allow-Headers'] = 'Content-Type, Authorization';
        headers['Vary'] = 'Origin';
      }
      res.writeHead(204, headers);
      res.end();
      return;
    }

    if (path === '/' || path === '/health') {
      send(res, db ? 200 : 503, {
        service: 'taos-passkey',
        status: db ? 'online' : 'firebase_error',
        error: firebaseError || undefined,
        allowedOrigins: ALLOWED,
        startedAt,
      }, origin);
      return;
    }

    const handler = routes[`${req.method} ${path}`];
    if (!handler) {
      send(res, 404, { error: 'Rota não encontrada.' }, origin);
      return;
    }
    if (!db) {
      send(res, 503, { error: 'Serviço sem conexão com o Firebase.' }, origin);
      return;
    }
    try {
      const body = req.method === 'POST' ? await readBody(req) : {};
      const out = await handler(req, body);
      send(res, 200, out, origin);
    } catch (e) {
      const status = e instanceof HttpError ? e.status : 500;
      if (status === 500) console.error('⚠️ [taos-passkey]', path, e);
      send(res, status, { error: status === 500 ? 'Erro interno. Tente de novo.' : e.message }, origin);
    }
  })
  .listen(PORT, '0.0.0.0', () => {
    console.log(`🚀 [taos-passkey] rodando na porta ${PORT} | origens: ${ALLOWED.join(', ') || '(só localhost)'}`);
  });

// Limpa desafios vencidos a cada 30 min.
setInterval(async () => {
  if (!db) return;
  try {
    const old = await db.collection(COL_CHALLENGES).where('expiresAt', '<', Date.now()).limit(300).get();
    const batch = db.batch();
    old.docs.forEach((d) => batch.delete(d.ref));
    if (!old.empty) await batch.commit();
  } catch (e) {
    console.error('⚠️ [taos-passkey] limpeza:', e.message);
  }
}, 30 * 60 * 1000).unref();

process.on('unhandledRejection', (e) => console.error('⚠️ [taos-passkey] unhandledRejection:', e && e.message ? e.message : e));
