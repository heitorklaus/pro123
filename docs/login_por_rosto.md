# Login por rosto (sem senha) — TAOS CRM

## Como funciona

| Onde | Tecnologia | O que o usuário vê |
|---|---|---|
| Notebook / computador (web) | Passkey (WebAuthn) | Windows Hello (rosto, digital ou PIN), Touch ID no Mac |
| Celular no navegador | Passkey (WebAuthn) | Face ID / desbloqueio por rosto ou digital |
| App Android / iOS | Biometria do aparelho (`local_auth`) | Face ID / rosto / digital |

- O rosto **nunca sai do aparelho**. O TAOS não guarda foto nem dado biométrico.
- O serviço `taos-passkey` confere a passkey (ou a chave do aparelho) e devolve um
  *custom token* do Firebase. Daí em diante o login é o mesmo de sempre
  (perfil no Firestore, conta ativa, `lastLoginAt`).
- Senha e Google continuam funcionando.

### Fluxo do usuário
1. Entra uma vez com senha ou Google.
2. Aparece "Entrar com o rosto?" → **Ativar** (ou depois em Personalizar 🎨 › Acesso › Login por rosto).
3. Nas próximas vezes: tela de login › **Entrar com rosto**.

## Publicar

### 1. Serviço `taos-passkey` (Easypanel)
1. Gere o Dockerfile: `python services/passkey/tool/build_easypanel.py`
2. Easypanel › projeto **mavis-ia** › criar app **taos-passkey** › Fonte › Dockerfile:
   cole `services/passkey/Dockerfile.easypanel`.
3. Ambiente:
   - `FIREBASE_SERVICE_ACCOUNT_JSON` = mesma conta de serviço do taos-monitoring / taos-nfse
   - `PASSKEY_ALLOWED_ORIGINS` = endereço(s) do painel, separados por vírgula, **sem barra no fim**
     (ex.: `https://app.seudominio.com.br`). `localhost` já é aceito para teste.
4. Domínio: `mavis-ia-taos-passkey.fpcvyb.easypanel.host` → porta **3000**.
5. Implantar e abrir `/health` (deve mostrar `"status":"online"`).

Se o domínio for outro, gere o painel com
`--dart-define=PASSKEY_API_URL=https://outro-endereco`.

### 2. Regras do Firestore
As coleções `auth_passkeys`, `auth_devices` e `auth_challenges` ficam fechadas para o
cliente (só o servidor). Publicar: `firebase deploy --only firestore:rules`.

### 3. Painel (taos-crm)
Implantar normalmente. O arquivo `web/passkey.js` já vai junto.

### 4. App do celular
Gerar o app de novo (Android: `MainActivity` agora é `FlutterFragmentActivity` e há a
permissão `USE_BIOMETRIC`; iOS: `NSFaceIDUsageDescription` no `Info.plist`).

## Observações
- A passkey é presa ao **domínio** do painel. Se o painel mudar de endereço, é preciso
  ativar de novo.
- Notebook sem câmera infravermelha do Windows Hello: o Windows pede PIN ou digital
  (continua sem a senha do TAOS).
- Remover aparelhos: Personalizar 🎨 › Acesso › Login por rosto › lixeira.
