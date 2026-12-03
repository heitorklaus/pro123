#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Fix das 3 edições que falharam (2, 3, 4) no bot Dockerfile.
Padrões exatos lidos do arquivo.
"""

path = r'c:\mavis\services\mavis_bot\Dockerfile.easypanel'
with open(path, 'r', encoding='utf-8', errors='replace') as f:
    content = f.read()

fixes = []

# =============================================================
# EDIÇÃO 2: Detectar showSeparatedPricing ANTES do if (db && sessionRef)
# Padrão exato lido do arquivo
# =============================================================
OLD_2 = (
    '        if (db && sessionRef) {\n'
    '          await db.runTransaction(async (transaction) => {\n'
    '            const currentDoc = await transaction.get(sessionRef);\n'
    '            const currentData = currentDoc.exists ? currentDoc.data() : {};\n'
)
NEW_2 = (
    '        // Detectar showSeparatedPricing do JSON ou de menções naturais no texto\n'
    '        const detectedSeparated =\n'
    '          parsed.showSeparatedPricing === true ? true :\n'
    '          parsed.showSeparatedPricing === false ? false :\n'
    '          /\\b(separa[dr]|separado|separados|separa\\s+pre|mostrar\\s+separa|valores\\s+separa|equipamento\\s+e\\s+servi|servi[cç]o\\s+[àa]?\\s*parte|distinto|breakdown)\\b/i.test(userText) ? true :\n'
    '          /\\b(nao\\s+separar|sem\\s+separar|junto|juntos|apenas\\s+total|somente\\s+total|tudo\\s+junto)\\b/i.test(userText) ? false :\n'
    '          null;\n'
    '\n'
    '        if (db && sessionRef) {\n'
    '          await db.runTransaction(async (transaction) => {\n'
    '            const currentDoc = await transaction.get(sessionRef);\n'
    '            const currentData = currentDoc.exists ? currentDoc.data() : {};\n'
)
if OLD_2 in content:
    content = content.replace(OLD_2, NEW_2)
    fixes.append('2: detectedSeparated antes do transaction')
else:
    fixes.append('2: FALHOU')

# =============================================================
# EDIÇÃO 3: transaction.set do kitData — adicionar showSeparatedPricing
# =============================================================
OLD_3 = (
    '              transaction.set(sessionRef, {\n'
    '                ...currentData,\n'
    '                kitData: newKit,\n'
    '                clientData: newClient,\n'
    '                servicePrice: servicePrice,\n'
    '                estimatedMonthlyKwh: monthlyKwh\n'
    '              }, { merge: true });\n'
)
NEW_3 = (
    '              transaction.set(sessionRef, {\n'
    '                ...currentData,\n'
    '                kitData: newKit,\n'
    '                clientData: newClient,\n'
    '                servicePrice: servicePrice,\n'
    '                estimatedMonthlyKwh: monthlyKwh,\n'
    '                ...(detectedSeparated !== null ? { showSeparatedPricing: detectedSeparated } : {}),\n'
    '              }, { merge: true });\n'
)
if OLD_3 in content:
    content = content.replace(OLD_3, NEW_3)
    fixes.append('3: showSeparatedPricing no transaction.set do kitData')
else:
    fixes.append('3: FALHOU')

# =============================================================
# EDIÇÃO 4: updatedFields — adicionar showSeparatedPricing antes do transaction.set final
# =============================================================
OLD_4 = (
    '              transaction.set(sessionRef, { ...currentData, ...updatedFields }, { merge: true });\n'
)
NEW_4 = (
    '              if (detectedSeparated !== null) updatedFields.showSeparatedPricing = detectedSeparated;\n'
    '              transaction.set(sessionRef, { ...currentData, ...updatedFields }, { merge: true });\n'
)
if OLD_4 in content:
    content = content.replace(OLD_4, NEW_4)
    fixes.append('4: showSeparatedPricing em updatedFields')
else:
    fixes.append('4: FALHOU')

print('\n=== RESULTADO ===')
for f in fixes:
    print(f'  {"OK" if "FALHOU" not in f else "FALHOU"}: {f}')

checks = {
    'detectedSeparated': 'detectedSeparated',
    'showSeparatedPricing no transaction kitData': '...(detectedSeparated !== null ? { showSeparatedPricing: detectedSeparated } : {})',
    'showSeparatedPricing em updatedFields': 'if (detectedSeparated !== null) updatedFields.showSeparatedPricing',
}
print('\n=== VERIFICAÇÃO ===')
for label, check in checks.items():
    present = check in content
    print(f'  {"OK" if present else "FALTANDO"}: {label}')

with open(path, 'w', encoding='utf-8') as f:
    f.write(content)
print('\nArquivo salvo!')

