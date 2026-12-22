"""Coloca o emissor de NFS-e dentro do Dockerfile do mavis-bot (idempotente).

Uso:  python services/nfse/tool/embed_in_bot.py
- garante `node-forge` no `npm install`;
- grava services/nfse/nfse_service.js como /app/nfse_service.js (heredoc NFSE_EOF);
- liga o serviço no app.listen, depois do startAdminNotifyService().
O Dockerfile do bot fica fora do git (tem chaves); este script só mexe nesses 3 pontos.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
BOT = ROOT / 'services' / 'mavis_bot' / 'Dockerfile.easypanel'
SRC = ROOT / 'services' / 'nfse' / 'nfse_service.js'

START = "  require('./nfse_service.js').startNfseService({ admin, getDb: () => db });"

doc = BOT.read_text(encoding='utf-8')
src = SRC.read_text(encoding='utf-8').replace('\r\n', '\n')
if '\nNFSE_EOF\n' in '\n' + src + '\n':
    sys.exit('nfse_service.js não pode ter uma linha "NFSE_EOF"')

# 1) dependência
doc, n = re.subn(r'(npm install express axios firebase-admin dotenv cors sharp)(?! node-forge)', r'\1 node-forge', doc, count=1)
if 'node-forge' not in doc:
    sys.exit('linha do npm install não encontrada')

# 2) arquivo do serviço (troca o bloco antigo, se houver)
block = "COPY <<'NFSE_EOF' /app/nfse_service.js\n" + src.rstrip('\n') + "\nNFSE_EOF\n\n"
doc = re.sub(r"COPY <<'NFSE_EOF' /app/nfse_service\.js\n.*?\nNFSE_EOF\n\n", '', doc, flags=re.S)
if '\nEXPOSE 3000' not in doc:
    sys.exit('EXPOSE 3000 não encontrado')
doc = doc.replace('\nEXPOSE 3000', '\n' + block + 'EXPOSE 3000', 1)

# 3) inicialização
if START not in doc:
    anchor = '  startAdminNotifyService();\n'
    if anchor not in doc:
        sys.exit('startAdminNotifyService() não encontrado')
    doc = doc.replace(anchor, anchor + START + '\n', 1)

BOT.write_text(doc, encoding='utf-8', newline='\n')
print('ok:', BOT)
