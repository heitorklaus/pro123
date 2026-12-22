"""Gera services/nfse/Dockerfile.easypanel (app taos-nfse no Easypanel).

Uso:  python services/nfse/tool/build_easypanel.py
Copie o arquivo gerado em Easypanel › taos-nfse › Fonte › Dockerfile, Guardar e Implantar.
Não tem segredo dentro: a chave do Firebase vem da variável FIREBASE_SERVICE_ACCOUNT_JSON.
"""
import pathlib
import sys

DIR = pathlib.Path(__file__).resolve().parents[1]
files = ['server.js', 'nfse_service.js']

parts = [
    'FROM node:20-alpine',
    '',
    'WORKDIR /app',
    '',
    'RUN npm init -y >/dev/null && \\',
    '  npm install --omit=dev firebase-admin@12 axios@1 node-forge@1',
    '',
]
for name in files:
    src = (DIR / name).read_text(encoding='utf-8').replace('\r\n', '\n').rstrip('\n')
    tag = 'NFSE_' + name.split('.')[0].upper() + '_EOF'
    if f'\n{tag}\n' in f'\n{src}\n':
        sys.exit(f'{name} contém a linha {tag}')
    parts += [f"COPY <<'{tag}' /app/{name}", src, tag, '']
parts += [
    'ENV NODE_ENV=production',
    'EXPOSE 3000',
    '',
    'CMD ["node", "server.js"]',
    '',
]
out = DIR / 'Dockerfile.easypanel'
out.write_text('\n'.join(parts), encoding='utf-8', newline='\n')
print('ok:', out)
