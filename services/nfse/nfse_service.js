// ═══════════════════════════════════════════════════════════════════════════
// 🧾 NFS-e (Padrão Nacional) — emissão DIRETO com o Governo (Sefin Nacional)
// ═══════════════════════════════════════════════════════════════════════════
// Roda dentro do mavis-bot (Node 20). O app nunca fala com o Governo: ele grava
// pedidos em `nfse_requests` e este serviço assina a DPS com o certificado A1 da
// empresa, envia por mTLS e grava o resultado em `nfse_invoices`.
//
// Coleções (todas só o backend escreve, exceto onde indicado):
//   nfse_requests/{id}        app cria { action, companyId, requestedBy, ... }
//   nfse_cert_uploads/{cid}   app cria { pfxB64, password } → apagado após ler
//   nfse_certificates/{cid}   chave+certificado CRIPTOGRAFADOS (ninguém lê pelo app)
//   nfse_invoices/{id}        notas emitidas (o app só lê)
//   nfse_counters/{key}       numeração da DPS por empresa/ambiente/série
//   nfse_city_config/{ibge}   mapa de cidades (superAdmin edita; backend grava `auto`)
//   nfse_settings/global      { versions: { '1': '1.01', '2': '1.02' }, signAlg } (superAdmin)
//
// Chave de criptografia do certificado: variável NFSE_ENC_KEY (qualquer texto
// longo). Sem ela, uma chave é gerada e guardada em system_secrets/nfse.
// ═══════════════════════════════════════════════════════════════════════════
'use strict';

const crypto = require('crypto');
const zlib = require('zlib');
const https = require('https');
const axios = require('axios');
const forge = require('node-forge');

const VER_APLIC = 'TAOS-CRM-1.0';
const NS_NFSE = 'http://www.sped.fazenda.gov.br/nfse';
const NS_DSIG = 'http://www.w3.org/2000/09/xmldsig#';
const C14N = 'http://www.w3.org/TR/2001/REC-xml-c14n-20010315';

const URLS = {
  sefin: { 1: 'https://sefin.nfse.gov.br/SefinNacional', 2: 'https://sefin.producaorestrita.nfse.gov.br/SefinNacional' },
  adn: { 1: 'https://adn.nfse.gov.br', 2: 'https://adn.producaorestrita.nfse.gov.br' },
};
// Produção ainda no leiaute 1.01; Produção Restrita exige 1.02 desde 08/12/2026.
// O superAdmin troca em nfse_settings/global (versions) quando a produção virar.
const DEFAULT_VERSIONS = { 1: '1.01', 2: '1.02' };

// ── Utilidades ───────────────────────────────────────────────────────────
const digits = (s) => String(s || '').replace(/\D/g, '');
const norm = (s) => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const el = (name, v) => (v === undefined || v === null || v === '' ? '' : `<${name}>${esc(v)}</${name}>`);
const money = (n) => Number(n || 0).toFixed(2);
const clip = (s, n) => String(s || '').replace(/\s+/g, ' ').trim().slice(0, n);

// Data/hora de Brasília no formato AAAA-MM-DDThh:mm:ss-03:00 (1 min no passado:
// a Sefin recusa dhEmi depois do horário dela — E0008).
function nowBrasilia(offsetMs = -60000) {
  const d = new Date(Date.now() + offsetMs - 3 * 3600 * 1000);
  return d.toISOString().slice(0, 19) + '-03:00';
}
const todayBrasilia = () => nowBrasilia(0).slice(0, 10);

// ── Mensagens de erro do Governo ─────────────────────────────────────────
function govMessages(data) {
  const list = (data && (data.erros || data.Erros)) || [];
  return (Array.isArray(list) ? list : [list]).map((m) => ({
    codigo: String(m.codigo || m.Codigo || ''),
    descricao: String(m.descricao || m.Descricao || m.mensagem || m.Mensagem || ''),
    complemento: String(m.complemento || m.Complemento || ''),
  }));
}
const FRIENDLY = {
  E0004: 'O identificador da DPS não confere com os dados.',
  E0006: 'O ambiente (teste/produção) não confere com o endereço do Governo.',
  E0008: 'A data de emissão ficou depois do horário do Governo. Tente de novo.',
  E0014: 'Esta DPS já gerou uma nota antes.',
  E0015: 'A data de competência não pode ser depois da emissão.',
  E0039: 'A cidade do prestador não emite pelo sistema nacional (usa sistema próprio).',
  E0084: 'O CNPJ não está no cadastro nacional deste ambiente.',
  E0116: 'A prefeitura exige a inscrição municipal do prestador.',
  E0120: 'A prefeitura não aceita a inscrição municipal do prestador: deixe em branco.',
  E0160: 'O regime (Simples/MEI) informado não confere com o cadastro da Receita.',
  E0310: 'Use o código de tributação nacional (6 dígitos), não o CNAE.',
  E0312: 'A prefeitura não liberou esse código de serviço.',
  E1235: 'O Governo recusou o formato do XML (versão do leiaute).',
};
function errorText(msgs, fallback) {
  if (!msgs.length) return fallback;
  return msgs.map((m) => `${m.codigo ? m.codigo + ': ' : ''}${FRIENDLY[m.codigo] || m.descricao}${m.complemento ? ' (' + m.complemento + ')' : ''}`).join(' | ');
}

// ── Certificado A1 (.pfx) ────────────────────────────────────────────────
function parsePfx(pfxB64, password) {
  const der = forge.util.decode64(String(pfxB64 || '').replace(/^data:[^,]*,/, ''));
  let p12;
  try {
    p12 = forge.pkcs12.pkcs12FromAsn1(forge.asn1.fromDer(der), false, String(password || ''));
  } catch (e) {
    throw new Error(/mac|password|invalid/i.test(e.message) ? 'Senha do certificado incorreta.' : 'Arquivo de certificado inválido (use o .pfx/.p12 do certificado A1).');
  }
  const bag = (type) => (p12.getBags({ bagType: type })[type] || []);
  const keyBag = bag(forge.pki.oids.pkcs8ShroudedKeyBag)[0] || bag(forge.pki.oids.keyBag)[0];
  if (!keyBag || !keyBag.key) throw new Error('O certificado não tem a chave privada (exporte o A1 com a chave).');
  const certs = bag(forge.pki.oids.certBag).map((b) => b.cert).filter(Boolean);
  const key = keyBag.key;
  const cert = certs.find((c) => c.publicKey && c.publicKey.n && c.publicKey.n.equals(key.n)) || certs[0];
  if (!cert) throw new Error('O arquivo não tem o certificado.');
  const cn = (cert.subject.getField('CN') || {}).value || '';
  // ICP-Brasil: CN = "RAZAO SOCIAL:12345678000199"; o CNPJ também vem no SAN (OID 2.16.76.1.3.3).
  let cnpj = (cn.match(/(\d{14})/) || [])[1] || '';
  if (!cnpj) {
    const raw = forge.asn1.toDer(forge.pki.certificateToAsn1(cert)).getBytes();
    cnpj = (raw.match(/\x06\x05\x60\x4c\x01\x03\x03[\s\S]{0,8}?(\d{14})/) || [])[1] || '';
  }
  return {
    keyPem: forge.pki.privateKeyToPem(key),
    certPem: forge.pki.certificateToPem(cert),
    chainPem: certs.filter((c) => c !== cert).map((c) => forge.pki.certificateToPem(c)).join(''),
    cn,
    cnpj,
    validFrom: cert.validity.notBefore,
    validTo: cert.validity.notAfter,
  };
}
const certB64 = (pem) => pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');

// ── Assinatura XMLDSig (enveloped, C14N inclusiva) ───────────────────────
// Montamos o XML sem espaços, comentários nem elementos vazios, com um único
// namespace padrão; assim a forma canônica do elemento assinado é o próprio
// texto com o xmlns herdado declarado nele.
function signXml({ rootOpen, rootClose, signedTag, signedXml, id, keyPem, certPem, alg }) {
  const sha = alg === 'sha256' ? 'sha256' : 'sha1';
  const sigMethod = sha === 'sha256' ? 'http://www.w3.org/2001/04/xmldsig-more#rsa-sha256' : `${NS_DSIG}rsa-sha1`;
  const digMethod = sha === 'sha256' ? 'http://www.w3.org/2001/04/xmlenc#sha256' : `${NS_DSIG}sha1`;
  const canonicalSigned = signedXml.replace(`<${signedTag} `, `<${signedTag} xmlns="${NS_NFSE}" `);
  const digest = crypto.createHash(sha).update(canonicalSigned, 'utf8').digest('base64');
  const signedInfoBody =
    `<CanonicalizationMethod Algorithm="${C14N}"></CanonicalizationMethod>` +
    `<SignatureMethod Algorithm="${sigMethod}"></SignatureMethod>` +
    `<Reference URI="#${id}"><Transforms>` +
    `<Transform Algorithm="${NS_DSIG}enveloped-signature"></Transform>` +
    `<Transform Algorithm="${C14N}"></Transform></Transforms>` +
    `<DigestMethod Algorithm="${digMethod}"></DigestMethod><DigestValue>${digest}</DigestValue></Reference>`;
  const canonicalSignedInfo = `<SignedInfo xmlns="${NS_DSIG}">${signedInfoBody}</SignedInfo>`;
  const signature = crypto.sign(sha, Buffer.from(canonicalSignedInfo, 'utf8'), keyPem).toString('base64');
  const sigXml =
    `<Signature xmlns="${NS_DSIG}"><SignedInfo>${signedInfoBody}</SignedInfo>` +
    `<SignatureValue>${signature}</SignatureValue>` +
    `<KeyInfo><X509Data><X509Certificate>${certB64(certPem)}</X509Certificate></X509Data></KeyInfo></Signature>`;
  return `<?xml version="1.0" encoding="UTF-8"?>${rootOpen}${signedXml}${sigXml}${rootClose}`;
}

// ── DPS ──────────────────────────────────────────────────────────────────
function dpsId(cLocEmi, cnpj, serie, nDPS) {
  return `DPS${String(cLocEmi).slice(0, 7)}2${String(cnpj).padStart(14, '0')}${String(serie).padStart(5, '0')}${String(nDPS).padStart(15, '0')}`;
}

/**
 * Monta a DPS (sem assinatura). `versao` 1.01 = leiaute da produção (20260209);
 * 1.02 = NT 009 (finNFSe/indDest obrigatórios, xDescServ depois do cNBS).
 */
function buildDps(p) {
  const novo = !['1.00', '1.01'].includes(p.versao);
  const id = dpsId(p.cLocEmi, p.cnpj, p.serie, p.nDPS);

  // Prestador = emitente: nome e endereço vêm do cadastro nacional (não informar).
  const regTrib = `<regTrib>${el('opSimpNac', p.opSimpNac)}${p.opSimpNac === 3 ? el('regApTribSN', p.regApTribSN || 1) : ''}${el('regEspTrib', p.regEspTrib || 0)}</regTrib>`;
  const prest = `<prest>${el('CNPJ', p.cnpj)}${p.sendIM ? el('IM', p.im) : ''}${regTrib}</prest>`;

  const t = p.toma || {};
  const tDoc = digits(t.doc);
  let toma = '';
  if (tDoc.length === 11 || tDoc.length === 14) {
    const end = t.cMun && digits(t.cep).length === 8 && t.street && t.number && t.district
      ? `<end><endNac>${el('cMun', t.cMun)}${el('CEP', digits(t.cep))}</endNac>${el('xLgr', clip(t.street, 255))}${el('nro', clip(t.number, 60))}${el('xCpl', clip(t.complement, 156))}${el('xBairro', clip(t.district, 60))}</end>`
      : '';
    const fone = digits(t.phone);
    toma = `<toma>${tDoc.length === 14 ? el('CNPJ', tDoc) : el('CPF', tDoc)}${el('xNome', clip(t.name, 300))}${end}` +
      `${fone.length >= 6 && fone.length <= 20 ? el('fone', fone) : ''}${/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(t.email || '') ? el('email', clip(t.email, 80)) : ''}</toma>`;
  }

  const desc = clip(p.xDescServ, 2000);
  const cServ = `<cServ>${el('cTribNac', p.cTribNac)}${el('cTribMun', p.cTribMun)}` +
    (novo ? `${el('cNBS', p.cNBS)}${el('xDescServ', desc)}` : `${el('xDescServ', desc)}${el('cNBS', p.cNBS)}`) + '</cServ>';
  const infoCompl = p.xInfComp ? `<infoCompl>${el('xInfComp', clip(p.xInfComp, 2000))}</infoCompl>` : '';
  const serv = `<serv><locPrest>${el('cLocPrestacao', p.cLocPrestacao || p.cLocEmi)}</locPrest>${cServ}${infoCompl}</serv>`;

  const pAliq = p.pAliq !== null && p.pAliq !== undefined && p.pAliq !== '' ? Number(p.pAliq).toFixed(2) : '';
  const tribMun = `<tribMun>${el('tribISSQN', 1)}${el('tpRetISSQN', p.tpRetISSQN || 1)}${pAliq ? el('pAliq', pAliq) : ''}</tribMun>`;
  const totTrib = p.opSimpNac === 3 && p.pTotTribSN
    ? `<totTrib>${el('pTotTribSN', Number(p.pTotTribSN).toFixed(2))}</totTrib>`
    : '<totTrib><indTotTrib>0</indTotTrib></totTrib>';
  const valores = `<valores><vServPrest>${el('vServ', money(p.vServ))}</vServPrest><trib>${tribMun}${totTrib}</trib></valores>`;

  const inf =
    el('tpAmb', p.tpAmb) + el('dhEmi', p.dhEmi) + el('verAplic', VER_APLIC) + el('serie', p.serie) +
    el('nDPS', p.nDPS) + el('dCompet', p.dCompet) + el('tpEmit', 1) + (novo ? el('finNFSe', 0) : '') +
    el('cLocEmi', p.cLocEmi) + prest + toma + (novo ? el('indDest', 0) : '') + serv + valores;

  return { id, rootOpen: `<DPS xmlns="${NS_NFSE}" versao="${p.versao}">`, rootClose: '</DPS>', signedTag: 'infDPS', signedXml: `<infDPS Id="${id}">${inf}</infDPS>` };
}

function buildCancel(p) {
  const id = `PRE${p.chave}101101`;
  const inf =
    el('tpAmb', p.tpAmb) + el('verAplic', VER_APLIC) + el('dhEvento', nowBrasilia()) + el('CNPJAutor', p.cnpj) +
    el('chNFSe', p.chave) +
    `<e101101>${el('xDesc', 'Cancelamento de NFS-e')}${el('cMotivo', p.cMotivo || 1)}${el('xMotivo', clip(p.xMotivo, 255))}</e101101>`;
  return { id, rootOpen: `<pedRegEvento xmlns="${NS_NFSE}" versao="${p.versao}">`, rootClose: '</pedRegEvento>', signedTag: 'infPedReg', signedXml: `<infPedReg Id="${id}">${inf}</infPedReg>` };
}

const gz64 = (xml) => zlib.gzipSync(Buffer.from(xml, 'utf8')).toString('base64');
const ungz64 = (b64) => zlib.gunzipSync(Buffer.from(String(b64 || ''), 'base64')).toString('utf8');
const xmlTag = (xml, tag) => ((xml || '').match(new RegExp(`<${tag}>([^<]*)</${tag}>`)) || [])[1] || '';

// ═══════════════════════════════════════════════════════════════════════════
function startNfseService({ admin, getDb }) {
  const db = () => getDb();
  if (!db()) return console.warn('⚠️ [NFS-e] Firebase indisponível: emissão de notas desligada.');
  const FieldValue = admin.firestore.FieldValue;
  console.log('🧾 [NFS-e] Emissão de notas de serviço (direto com o Governo) ativa.');

  // ── Chave de criptografia dos certificados ─────────────────────────────
  let encKeyPromise = null;
  function encKey() {
    if (!encKeyPromise) {
      encKeyPromise = (async () => {
        if (process.env.NFSE_ENC_KEY) return crypto.createHash('sha256').update(process.env.NFSE_ENC_KEY).digest();
        const ref = db().collection('system_secrets').doc('nfse');
        const snap = await ref.get();
        let k = snap.exists ? snap.data().key : null;
        if (!k) {
          k = crypto.randomBytes(32).toString('base64');
          await ref.set({ key: k, createdAt: FieldValue.serverTimestamp() });
          console.warn('⚠️ [NFS-e] NFSE_ENC_KEY não definida: chave gerada em system_secrets/nfse.');
        }
        return Buffer.from(k, 'base64');
      })();
    }
    return encKeyPromise;
  }
  async function encrypt(obj) {
    const iv = crypto.randomBytes(12);
    const c = crypto.createCipheriv('aes-256-gcm', await encKey(), iv);
    const data = Buffer.concat([c.update(JSON.stringify(obj), 'utf8'), c.final()]);
    return { iv: iv.toString('base64'), tag: c.getAuthTag().toString('base64'), data: data.toString('base64') };
  }
  async function decrypt(e) {
    const d = crypto.createDecipheriv('aes-256-gcm', await encKey(), Buffer.from(e.iv, 'base64'));
    d.setAuthTag(Buffer.from(e.tag, 'base64'));
    return JSON.parse(Buffer.concat([d.update(Buffer.from(e.data, 'base64')), d.final()]).toString('utf8'));
  }

  // Certificado + agente mTLS por empresa (cache pela data de envio).
  const certCache = new Map();
  async function loadCert(companyId) {
    const snap = await db().collection('nfse_certificates').doc(companyId).get();
    if (!snap.exists) throw new Error('Envie o certificado digital A1 da empresa em Notas Fiscais › Configurações.');
    const v = snap.data();
    const stamp = String(v.updatedAt?.toMillis?.() || '');
    const hit = certCache.get(companyId);
    if (hit && hit.stamp === stamp) return hit;
    const c = await decrypt(v.enc);
    if (new Date(c.validTo) < new Date()) throw new Error('O certificado digital da empresa venceu. Envie o novo.');
    const agent = new https.Agent({ key: c.keyPem, cert: c.certPem + (c.chainPem || ''), keepAlive: true });
    const entry = { ...c, agent, stamp };
    certCache.set(companyId, entry);
    return entry;
  }

  async function sysConfig() {
    const s = await db().collection('nfse_settings').doc('global').get();
    const v = s.exists ? s.data() : {};
    return { versions: { ...DEFAULT_VERSIONS, ...(v.versions || {}) }, signAlg: v.signAlg || 'sha1' };
  }

  async function govCall(method, url, agent, body, opts = {}) {
    try {
      const res = await axios({ method, url, data: body, httpsAgent: agent, timeout: 60000, validateStatus: () => true,
        headers: { 'Content-Type': 'application/json', Accept: opts.binary ? 'application/pdf, */*' : 'application/json' },
        responseType: opts.binary ? 'arraybuffer' : 'json' });
      return res;
    } catch (e) {
      throw new Error(`Sem resposta do Governo (${e.code || e.message}). Tente de novo em alguns minutos.`);
    }
  }

  // ── Código IBGE pela cidade/UF (API pública do IBGE, com cache) ─────────
  const ibgeCache = new Map();
  async function ibgeCode(city, uf) {
    uf = String(uf || '').trim().toUpperCase();
    if (!city || uf.length !== 2) return '';
    if (!ibgeCache.has(uf)) {
      try {
        const r = await axios.get(`https://servicodados.ibge.gov.br/api/v1/localidades/estados/${uf}/municipios`, { timeout: 20000 });
        ibgeCache.set(uf, (r.data || []).map((m) => ({ id: String(m.id), n: norm(m.nome) })));
      } catch (_) { return ''; }
    }
    const n = norm(city);
    return (ibgeCache.get(uf).find((m) => m.n === n) || {}).id || '';
  }

  // ── Mapa de cidades: o que o superAdmin marcou vence o automático ───────
  async function cityRoute(ibge, uf) {
    const [c, s] = await Promise.all([
      db().collection('nfse_city_config').doc(String(ibge)).get(),
      db().collection('nfse_city_config').doc(`UF-${String(uf || '').toUpperCase()}`).get(),
    ]);
    const cfg = c.exists ? c.data() : (s.exists ? s.data() : null);
    if (!cfg) return { provider: 'gov', blocked: false };
    const status = cfg.manualStatus || cfg.autoStatus || 'ok';
    return { provider: cfg.provider || 'gov', blocked: status === 'blocked', cfg };
  }

  async function checkCity(companyId, ibge, city, uf) {
    const cert = await loadCert(companyId);
    const results = {};
    for (const amb of [2, 1]) {
      const r = await govCall('get', `${URLS.adn[amb]}/parametrizacao/${ibge}/convenio`, cert.agent);
      results[amb] = r.status === 200 ? (r.data?.parametrosConvenio || r.data || {}) : { erro: r.status };
    }
    const prod = results[1] || {};
    const autoStatus = prod.erro ? null : (Number(prod.aderenteEmissorNacional) === 1 || Number(prod.aderenteAmbienteNacional) === 1 ? 'ok' : 'blocked');
    await db().collection('nfse_city_config').doc(String(ibge)).set({
      ibge: String(ibge), city: city || '', uf: String(uf || '').toUpperCase(),
      ...(autoStatus ? { autoStatus } : {}),
      auto: { producao: results[1], homologacao: results[2], checkedAt: FieldValue.serverTimestamp() },
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    return autoStatus;
  }

  // ── Numeração da DPS ───────────────────────────────────────────────────
  async function nextNumber(companyId, tpAmb, serie) {
    const ref = db().collection('nfse_counters').doc(`${companyId}_${tpAmb}_${serie}`);
    return db().runTransaction(async (tx) => {
      const s = await tx.get(ref);
      const n = (s.exists ? Number(s.data().next) : 1) || 1;
      tx.set(ref, { next: n + 1, companyId, tpAmb, serie, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
      return n;
    });
  }

  // ── Quem pediu pertence à empresa? (as regras deixam qualquer logado criar) ─
  async function canAct(uid, companyId) {
    if (!uid) return false;
    if (uid === companyId) return true;
    const u = await db().collection('users').doc(uid).get();
    if (!u.exists) return false;
    const d = u.data();
    const role = String(d.role || '').toLowerCase();
    if (['superadmin', 'master'].includes(role) || String(d.email || '').toLowerCase() === 'heitorklaus@hotmail.com') return true;
    return d.companyId === companyId && ['admin', 'manager'].includes(role);
  }

  async function companyFiscal(companyId) {
    const s = await db().collection('companies').doc(companyId).get();
    if (!s.exists) throw new Error('Empresa não encontrada.');
    const c = s.data();
    const f = c.nfse || {};
    const cnpj = digits(f.cnpj || c.document || c.cnpj);
    if (cnpj.length !== 14) throw new Error('Informe o CNPJ da empresa em Notas Fiscais › Configurações.');
    let ibge = digits(f.codMunIbge);
    if (ibge.length !== 7) ibge = await ibgeCode(c.city, c.state);
    if (ibge.length !== 7) throw new Error('Informe o código IBGE da cidade da empresa em Notas Fiscais › Configurações.');
    return { company: c, f, cnpj, ibge };
  }

  // ═════════════════════════════════════════════════════════════════════
  // Ações
  // ═════════════════════════════════════════════════════════════════════
  async function actCertUpload(req) {
    const ref = db().collection('nfse_cert_uploads').doc(req.companyId);
    const up = await ref.get();
    if (!up.exists) throw new Error('Arquivo do certificado não encontrado. Envie de novo.');
    const { pfxB64, password } = up.data();
    await ref.delete().catch(() => {});
    const c = parsePfx(pfxB64, password);
    if (new Date(c.validTo) < new Date()) throw new Error('Este certificado já venceu.');
    const comp = await db().collection('companies').doc(req.companyId).get();
    const compCnpj = digits(comp.exists ? (comp.data().nfse?.cnpj || comp.data().document) : '');
    const warn = c.cnpj && compCnpj.length === 14 && c.cnpj !== compCnpj ? `Atenção: o certificado é do CNPJ ${c.cnpj}, diferente do cadastro (${compCnpj}).` : '';
    await db().collection('nfse_certificates').doc(req.companyId).set({
      enc: await encrypt({ keyPem: c.keyPem, certPem: c.certPem, chainPem: c.chainPem, validTo: c.validTo.toISOString() }),
      updatedAt: FieldValue.serverTimestamp(),
    });
    certCache.delete(req.companyId);
    await db().collection('companies').doc(req.companyId).set({ nfse: { cert: {
      cn: c.cn, cnpj: c.cnpj, validFrom: c.validFrom.toISOString(), validTo: c.validTo.toISOString(),
      uploadedAt: FieldValue.serverTimestamp(), uploadedBy: req.requestedBy,
    } } }, { merge: true });
    // Já confere a cidade com o certificado novo (não trava se falhar).
    let cityMsg = '';
    try {
      const { ibge, company } = await companyFiscal(req.companyId);
      const st = await checkCity(req.companyId, ibge, company.city, company.state);
      if (st === 'blocked') cityMsg = ' Atenção: a cidade da empresa não emite pelo sistema nacional.';
    } catch (_) {}
    return `Certificado salvo (${c.cn || 'A1'}, válido até ${c.validTo.toLocaleDateString('pt-BR')}).${warn ? ' ' + warn : ''}${cityMsg}`;
  }

  async function actCheckCity(req) {
    const { ibge, company } = await companyFiscal(req.companyId);
    const st = await checkCity(req.companyId, ibge, company.city, company.state);
    if (st === 'ok') return `${company.city || 'A cidade'} emite pelo sistema nacional.`;
    if (st === 'blocked') return `${company.city || 'A cidade'} NÃO emite pelo sistema nacional.`;
    return 'Não foi possível consultar a cidade agora.';
  }

  async function actEmit(req, reqRef) {
    const { company, f, cnpj, ibge } = await companyFiscal(req.companyId);
    const route = await cityRoute(ibge, company.state);
    if (route.provider === 'api') throw new Error('Esta cidade está configurada para emitir por um serviço de API, que ainda não foi ativado. Fale com o suporte do TAOS.');
    if (route.blocked) throw new Error(`A emissão direta com o Governo ainda não funciona em ${company.city || 'sua cidade'}. Fale com o suporte do TAOS.`);

    const p = req.payload || {};
    const vServ = Number(String(p.valor ?? '').replace(',', '.'));
    if (!(vServ > 0)) throw new Error('Informe o valor do serviço.');
    const clientSnap = p.clientId ? await db().collection('clients').doc(String(p.clientId)).get() : null;
    const cl = clientSnap && clientSnap.exists ? clientSnap.data() : {};
    if (clientSnap && clientSnap.exists && cl.companyId && cl.companyId !== req.companyId) throw new Error('Cliente de outra empresa.');
    const tDoc = digits(p.tomadorDoc || cl.document);
    if (tDoc.length !== 11 && tDoc.length !== 14) throw new Error('O cliente precisa ter CPF ou CNPJ cadastrado.');
    const tCity = p.tomadorCity || cl.city;
    const tUf = p.tomadorUf || cl.state;

    const tpAmb = f.environment === 'producao' ? 1 : 2;
    const cert = await loadCert(req.companyId); // antes de gastar um número de DPS
    const cfg = await sysConfig();
    const serie = String(digits(f.serie) || '1').replace(/^0+(?=\d)/, '');
    const nDPS = await nextNumber(req.companyId, tpAmb, serie);
    const dhEmi = nowBrasilia();
    const dCompet = /^\d{4}-\d{2}-\d{2}$/.test(p.dCompet || '') && p.dCompet <= dhEmi.slice(0, 10) ? p.dCompet : dhEmi.slice(0, 10);
    const opSimpNac = Number(f.opSimpNac || 3);
    const issRetido = p.issRetido === true;

    const dps = buildDps({
      versao: cfg.versions[tpAmb], tpAmb, dhEmi, serie, nDPS, dCompet, cLocEmi: ibge,
      cnpj, im: digits(f.im), sendIM: f.sendIM === true && digits(f.im).length > 0,
      opSimpNac, regApTribSN: Number(f.regApTribSN || 1), regEspTrib: Number(f.regEspTrib || 0),
      toma: {
        doc: tDoc, name: p.tomadorNome || cl.name, email: p.tomadorEmail || cl.email, phone: p.tomadorFone || cl.phone,
        cep: p.tomadorCep || cl.zipCode, street: p.tomadorRua || cl.street, number: p.tomadorNumero || cl.addressNumber,
        complement: p.tomadorCompl || cl.complement, district: p.tomadorBairro || cl.neighborhood,
        cMun: await ibgeCode(tCity, tUf),
      },
      cLocPrestacao: digits(p.cLocPrestacao) || (await ibgeCode(p.localCity || tCity, p.localUf || tUf)) || ibge,
      cTribNac: digits(p.cTribNac || f.cTribNac || '140601').padStart(6, '0'),
      cTribMun: digits(f.cTribMun) || '',
      cNBS: digits(p.cNBS || f.cNBS).length === 9 ? digits(p.cNBS || f.cNBS) : '',
      xDescServ: p.descricao || f.descTemplate || 'Serviço de instalação de sistema de energia solar fotovoltaica.',
      xInfComp: p.infoCompl || '',
      vServ, tpRetISSQN: issRetido ? 2 : 1,
      // Alíquota só vai quando há retenção ou quando a empresa pediu para informar sempre.
      pAliq: (issRetido || f.sendAliq === true) && f.pAliq ? Number(String(f.pAliq).replace(',', '.')) : null,
      pTotTribSN: opSimpNac === 3 ? Number(String(f.pTotTribSN || '6').replace(',', '.')) : null,
    });

    const invRef = db().collection('nfse_invoices').doc(reqRef.id);
    const base = {
      companyId: req.companyId, clientId: p.clientId || null, clientName: p.tomadorNome || cl.name || '',
      tomadorDoc: tDoc, valor: vServ, descricao: clip(p.descricao || f.descTemplate || '', 2000),
      environment: tpAmb === 1 ? 'producao' : 'homologacao', serie, nDPS, idDps: dps.id, dCompet,
      versao: cfg.versions[tpAmb], issRetido, contractId: p.contractId || null,
      createdBy: req.requestedBy, createdAt: FieldValue.serverTimestamp(),
    };
    await invRef.set({ ...base, status: 'processing' }, { merge: true });

    const xml = signXml({ ...dps, keyPem: cert.keyPem, certPem: cert.certPem, alg: cfg.signAlg });
    let res;
    try {
      res = await govCall('post', `${URLS.sefin[tpAmb]}/nfse`, cert.agent, { dpsXmlGZipB64: gz64(xml) });
    } catch (e) {
      await invRef.set({ status: 'unknown', error: `${e.message} Use "Consultar" para ver se a nota saiu.` }, { merge: true });
      throw e;
    }
    const msgs = govMessages(res.data);
    if (res.status >= 200 && res.status < 300 && res.data?.chaveAcesso) {
      let nfseXml = '';
      try { nfseXml = ungz64(res.data.nfseXmlGZipB64); } catch (_) {}
      const numero = xmlTag(nfseXml, 'nNFSe');
      await invRef.set({
        status: 'authorized', chaveAcesso: res.data.chaveAcesso, numero, nfseXml,
        alertas: (res.data.alertas || []).slice(0, 10), error: null, authorizedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
      return `Nota ${numero ? 'nº ' + numero + ' ' : ''}emitida${tpAmb === 2 ? ' (AMBIENTE DE TESTE, sem valor fiscal)' : ''}.`;
    }
    const text = errorText(msgs, res.status === 403 || res.status === 401
      ? 'O Governo recusou o certificado (precisa ser um A1 ICP-Brasil válido, do CNPJ da empresa).'
      : `O Governo respondeu ${res.status}.`);
    await invRef.set({ status: 'rejected', error: text, erros: msgs.slice(0, 10), httpStatus: res.status }, { merge: true });
    throw new Error(`Nota recusada: ${text}`);
  }

  async function invoiceFor(req) {
    const id = String(req.payload?.invoiceId || '');
    const s = id ? await db().collection('nfse_invoices').doc(id).get() : null;
    if (!s || !s.exists || s.data().companyId !== req.companyId) throw new Error('Nota não encontrada.');
    return { ref: s.ref, inv: s.data() };
  }
  const ambOf = (inv) => (inv.environment === 'producao' ? 1 : 2);

  async function actCancel(req) {
    const { ref, inv } = await invoiceFor(req);
    if (inv.status !== 'authorized' || !inv.chaveAcesso) throw new Error('Só dá para cancelar nota emitida.');
    const motivo = clip(req.payload?.motivo, 255);
    if (motivo.length < 15) throw new Error('Escreva o motivo do cancelamento (pelo menos 15 letras).');
    const { cnpj } = await companyFiscal(req.companyId);
    const cfg = await sysConfig();
    const cert = await loadCert(req.companyId);
    const tpAmb = ambOf(inv);
    const ev = buildCancel({ chave: inv.chaveAcesso, tpAmb, cnpj, versao: cfg.versions[tpAmb], cMotivo: Number(req.payload?.cMotivo || 1), xMotivo: motivo });
    const xml = signXml({ ...ev, keyPem: cert.keyPem, certPem: cert.certPem, alg: cfg.signAlg });
    const res = await govCall('post', `${URLS.sefin[tpAmb]}/nfse/${inv.chaveAcesso}/eventos`, cert.agent, { pedidoRegistroEventoXmlGZipB64: gz64(xml) });
    if (res.status >= 200 && res.status < 300) {
      await ref.set({ status: 'cancelled', cancelReason: motivo, cancelledAt: FieldValue.serverTimestamp(), cancelledBy: req.requestedBy }, { merge: true });
      return 'Nota cancelada.';
    }
    throw new Error(`Cancelamento recusado: ${errorText(govMessages(res.data), `O Governo respondeu ${res.status}.`)}`);
  }

  async function actPdf(req) {
    const { inv } = await invoiceFor(req);
    if (!inv.chaveAcesso) throw new Error('A nota ainda não tem chave de acesso.');
    const cert = await loadCert(req.companyId);
    const res = await govCall('get', `${URLS.adn[ambOf(inv)]}/danfse/${inv.chaveAcesso}`, cert.agent, undefined, { binary: true });
    if (res.status !== 200) throw new Error(`O Governo não devolveu o PDF agora (${res.status}). Tente de novo.`);
    return { message: 'PDF pronto.', pdfBase64: Buffer.from(res.data).toString('base64') };
  }

  async function actConsult(req) {
    const { ref, inv } = await invoiceFor(req);
    const cert = await loadCert(req.companyId);
    const tpAmb = ambOf(inv);
    const r = await govCall('get', `${URLS.sefin[tpAmb]}/dps/${inv.idDps}`, cert.agent);
    if (r.status === 200 && r.data?.chaveAcesso) {
      const n = await govCall('get', `${URLS.sefin[tpAmb]}/nfse/${r.data.chaveAcesso}`, cert.agent);
      let nfseXml = '';
      try { nfseXml = ungz64(n.data?.nfseXmlGZipB64); } catch (_) {}
      await ref.set({ status: inv.status === 'cancelled' ? 'cancelled' : 'authorized', chaveAcesso: r.data.chaveAcesso, numero: xmlTag(nfseXml, 'nNFSe') || inv.numero || '', ...(nfseXml ? { nfseXml } : {}), error: null }, { merge: true });
      return 'A nota consta no Governo.';
    }
    if (r.status === 404) {
      if (['unknown', 'processing'].includes(inv.status)) await ref.set({ status: 'rejected', error: 'A nota não chegou ao Governo. Emita de novo.' }, { merge: true });
      return 'A nota não consta no Governo.';
    }
    throw new Error(`Consulta falhou (${r.status}).`);
  }

  const ACTIONS = { cert_upload: actCertUpload, check_city: actCheckCity, emit: actEmit, cancel: actCancel, pdf: actPdf, consult: actConsult };

  // ── Fila: um pedido por vez por empresa ─────────────────────────────────
  const queues = new Map();
  function enqueue(key, job) {
    const prev = queues.get(key) || Promise.resolve();
    const next = prev.then(job, job);
    queues.set(key, next);
    next.finally(() => { if (queues.get(key) === next) queues.delete(key); });
  }

  async function processRequest(doc) {
    const ref = doc.ref;
    const req = doc.data() || {};
    const done = (status, extra) => ref.set({ status, ...extra, processedAt: FieldValue.serverTimestamp() }, { merge: true }).catch(() => {});
    try {
      const fn = ACTIONS[req.action];
      if (!fn) return done('error', { message: 'Ação desconhecida.' });
      if (!req.companyId || !(await canAct(req.requestedBy, req.companyId))) return done('error', { message: 'Sem permissão para esta empresa.' });
      const out = await fn(req, ref);
      const r = typeof out === 'string' ? { message: out } : out;
      await done('done', r);
    } catch (e) {
      console.error(`⚠️ [NFS-e] ${req.action} (${req.companyId}):`, e.message);
      await done('error', { message: e.message });
    }
  }

  db().collection('nfse_requests').where('status', '==', 'pending').onSnapshot((snap) => {
    for (const ch of snap.docChanges()) {
      if (ch.type !== 'added') continue;
      const doc = ch.doc;
      doc.ref.set({ status: 'processing' }, { merge: true }).catch(() => {});
      enqueue(String(doc.data()?.companyId || "x"), () => processRequest(doc));
    }
  }, (err) => console.error('⚠️ [NFS-e] listener:', err.message));

  seedCities().catch((e) => console.warn('⚠️ [NFS-e] lista inicial de cidades:', e.message));

  // Lista inicial (pesquisa de dez/2026: cidades com sistema próprio). O superAdmin
  // revisa em Notas Fiscais › Cidades; a consulta automática confirma pelo convênio.
  async function seedCities() {
    const mark = db().collection('system_config').doc('nfse_city_seed');
    if ((await mark.get()).exists) return;
    const seed = [
      ['3550308', 'São Paulo', 'SP', 'Emissor próprio da prefeitura (NFS-e paulistana).'],
      ['3505708', 'Barueri', 'SP', 'Mantém sistema próprio.'],
      ['3522406', 'Itapeva', 'SP', 'Mantém sistema próprio.'],
      ['3518800', 'Guarulhos', 'SP', 'Usa sistema da prefeitura.'],
      ['3548708', 'São Bernardo do Campo', 'SP', 'Usa sistema da prefeitura.'],
    ];
    const batch = db().batch();
    for (const [ibge, city, uf, note] of seed) {
      batch.set(db().collection('nfse_city_config').doc(ibge), {
        ibge, city, uf, manualStatus: 'blocked', provider: 'gov', note: `${note} (lista inicial, confirmar)`,
        source: 'seed', updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    }
    batch.set(mark, { at: FieldValue.serverTimestamp(), count: seed.length });
    await batch.commit();
    console.log(`🧾 [NFS-e] Lista inicial: ${seed.length} cidade(s) marcadas como fora do sistema nacional.`);
  }
}

module.exports = { startNfseService, _test: { buildDps, buildCancel, signXml, dpsId, parsePfx, nowBrasilia, norm } };
