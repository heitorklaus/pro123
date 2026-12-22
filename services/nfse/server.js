// taos-nfse — serviço separado só para as Notas Fiscais (NFS-e direto com o Governo).
// Variáveis de ambiente (Easypanel › taos-nfse › Ambiente):
//   FIREBASE_SERVICE_ACCOUNT_JSON  mesma conta de serviço do taos-monitoring (JSON inteiro)
//   NFSE_ENC_KEY                   opcional: chave para criptografar os certificados
//   PORT                           opcional (padrão 3000)
'use strict';

const http = require('http');
const admin = require('firebase-admin');
const { startNfseService } = require('./nfse_service.js');

const PORT = Number(process.env.PORT || 3000);
const startedAt = new Date();
let db = null;
let firebaseError = '';

try {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '';
  if (!raw.trim()) throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON não definida');
  const sa = JSON.parse(raw);
  admin.initializeApp({ credential: admin.credential.cert(sa) });
  db = admin.firestore();
  console.log(`✅ [taos-nfse] Firebase conectado (projeto ${sa.project_id}).`);
} catch (e) {
  firebaseError = e.message;
  console.error('❌ [taos-nfse] Firebase:', e.message);
}

http
  .createServer((req, res) => {
    if (req.url === '/health' || req.url === '/') {
      res.writeHead(db ? 200 : 503, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ service: 'taos-nfse', status: db ? 'online' : 'firebase_error', error: firebaseError || undefined, startedAt }));
      return;
    }
    res.writeHead(404);
    res.end();
  })
  .listen(PORT, '0.0.0.0', () => {
    console.log(`🚀 [taos-nfse] rodando na porta ${PORT}`);
    if (db) startNfseService({ admin, getDb: () => db });
  });

process.on('unhandledRejection', (e) => console.error('⚠️ [taos-nfse] unhandledRejection:', e && e.message ? e.message : e));
