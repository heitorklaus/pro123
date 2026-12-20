"""Gera o Dockerfile.easypanel deste serviço com todo o código embutido via heredoc
(mesmo padrão dos outros microserviços). Rode sempre que alterar algum .dart:

    python services/monitoring_microservice/tool/build_easypanel.py
"""
from pathlib import Path

root = Path(__file__).resolve().parent.parent
files = [root / 'pubspec.yaml'] + sorted((root / 'lib').rglob('*.dart')) + [root / 'bin' / 'server.dart']

out = [
    '# GERADO AUTOMATICAMENTE por tool/build_easypanel.py - nao edite a mao.',
    'FROM dart:stable AS build',
    '',
    'WORKDIR /app',
    '',
]
for f in files:
    rel = f.relative_to(root).as_posix()
    text = f.read_text(encoding='utf-8')
    if any(line.strip() == 'EOF' for line in text.splitlines()):
        raise SystemExit(f'{rel} contem uma linha "EOF"; troque o delimitador.')
    parent = Path(rel).parent.as_posix()
    if parent != '.':
        out.append(f'RUN mkdir -p /app/{parent}')
    out.append(f"RUN cat <<'EOF' > /app/{rel}")
    out.append(text.rstrip('\n'))
    out.append('EOF')
    out.append('')
    if rel == 'pubspec.yaml':
        out.append('RUN dart pub get')
        out.append('')

out += [
    'RUN dart compile exe bin/server.dart -o bin/server',
    '',
    'FROM debian:bookworm-slim',
    'RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*',
    'WORKDIR /app',
    'COPY --from=build /app/bin/server /app/bin/server',
    '',
    'EXPOSE 8080',
    'CMD ["/app/bin/server"]',
    '',
]
(root / 'Dockerfile.easypanel').write_text('\n'.join(out), encoding='utf-8', newline='\n')
print(f'Dockerfile.easypanel gerado com {len(files)} arquivos.')
