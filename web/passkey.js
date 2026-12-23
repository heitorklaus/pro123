// Login por rosto (passkeys / WebAuthn) — usado pelo Flutter Web do TAOS CRM.
// Converte as opções JSON do servidor (taos-passkey) para a API do navegador e volta.
(function () {
  'use strict';

  function b64urlToBuf(s) {
    s = String(s).replace(/-/g, '+').replace(/_/g, '/');
    while (s.length % 4) s += '=';
    var bin = atob(s);
    var out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out.buffer;
  }

  function bufToB64url(buf) {
    var bytes = new Uint8Array(buf);
    var bin = '';
    for (var i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }

  function friendlyError(e) {
    var name = e && e.name;
    if (name === 'NotAllowedError') return 'Cancelado ou tempo esgotado.';
    if (name === 'InvalidStateError') return 'Este aparelho já está cadastrado para login por rosto.';
    if (name === 'SecurityError') return 'Este endereço não permite login por rosto (precisa ser HTTPS).';
    if (name === 'NotSupportedError') return 'Este navegador não suporta login por rosto.';
    return (e && e.message) || String(e);
  }

  async function isAvailable() {
    try {
      if (!window.PublicKeyCredential) return false;
      if (!PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable) return false;
      return await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
    } catch (_) {
      return false;
    }
  }

  async function register(optionsJson) {
    var o = JSON.parse(optionsJson);
    o.challenge = b64urlToBuf(o.challenge);
    o.user.id = b64urlToBuf(o.user.id);
    (o.excludeCredentials || []).forEach(function (c) {
      c.id = b64urlToBuf(c.id);
    });
    var cred;
    try {
      cred = await navigator.credentials.create({ publicKey: o });
    } catch (e) {
      throw new Error(friendlyError(e));
    }
    var r = cred.response;
    return JSON.stringify({
      id: cred.id,
      rawId: bufToB64url(cred.rawId),
      type: cred.type,
      authenticatorAttachment: cred.authenticatorAttachment || undefined,
      clientExtensionResults: cred.getClientExtensionResults ? cred.getClientExtensionResults() : {},
      response: {
        clientDataJSON: bufToB64url(r.clientDataJSON),
        attestationObject: bufToB64url(r.attestationObject),
        transports: r.getTransports ? r.getTransports() : [],
      },
    });
  }

  async function authenticate(optionsJson) {
    var o = JSON.parse(optionsJson);
    o.challenge = b64urlToBuf(o.challenge);
    (o.allowCredentials || []).forEach(function (c) {
      c.id = b64urlToBuf(c.id);
    });
    var cred;
    try {
      cred = await navigator.credentials.get({ publicKey: o });
    } catch (e) {
      throw new Error(friendlyError(e));
    }
    var r = cred.response;
    return JSON.stringify({
      id: cred.id,
      rawId: bufToB64url(cred.rawId),
      type: cred.type,
      authenticatorAttachment: cred.authenticatorAttachment || undefined,
      clientExtensionResults: cred.getClientExtensionResults ? cred.getClientExtensionResults() : {},
      response: {
        clientDataJSON: bufToB64url(r.clientDataJSON),
        authenticatorData: bufToB64url(r.authenticatorData),
        signature: bufToB64url(r.signature),
        userHandle: r.userHandle ? bufToB64url(r.userHandle) : undefined,
      },
    });
  }

  window.taosPasskey = {
    isAvailable: isAvailable,
    register: register,
    authenticate: authenticate,
  };
})();
