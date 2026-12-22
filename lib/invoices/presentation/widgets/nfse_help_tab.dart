import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../monitoring/presentation/widgets/monitoring_ui.dart' show MonPalette;
import '../../data/nfse_repository.dart' show normCity;

class _Help {
  final String category;
  final IconData icon;
  final String question;
  final List<String> steps;
  final String? tip;
  final List<String> keywords;
  const _Help(this.category, this.icon, this.question, this.steps, {this.tip, this.keywords = const []});
}

const _items = <_Help>[
  // ── Começar ────────────────────────────────────────────────────────────
  _Help('Começar', Icons.rocket_launch_rounded, 'Primeira vez: como deixar tudo pronto para emitir?', [
    'Abra a aba Configurações.',
    'Em Ambiente, deixe "Teste (homologação)".',
    'Preencha CNPJ, inscrição municipal, código IBGE da cidade (clique na lupa) e o regime (Simples, MEI ou não optante).',
    'Em Serviço, confira o código de tributação (140601 = instalação e montagem) e a alíquota do ISS com o seu contador.',
    'Clique em SALVAR CONFIGURAÇÕES.',
    'Em Certificado digital A1, escolha o arquivo .pfx, digite a senha e clique em ENVIAR CERTIFICADO.',
    'Volte para a aba Notas e emita uma nota de teste.',
  ], tip: 'Só ligue Produção depois que uma nota de teste sair certinha.', keywords: ['configurar', 'inicio', 'começar', 'primeira', 'setup']),
  _Help('Começar', Icons.lock_rounded, 'Como enviar o certificado digital A1?', [
    'Peça ao seu contador ou à certificadora o arquivo .pfx (ou .p12) do certificado A1 da empresa e a senha dele.',
    'Vá em Notas Fiscais › Configurações › Certificado digital A1.',
    'Clique em "Escolher arquivo .pfx" e selecione o arquivo.',
    'Digite a senha do certificado.',
    'Clique em ENVIAR CERTIFICADO e espere a mensagem verde com a validade.',
  ], tip: 'O certificado A3 (cartão/token) não funciona: precisa ser o A1 (arquivo). Ele fica guardado criptografado no servidor.', keywords: ['certificado', 'pfx', 'p12', 'a1', 'senha', 'token']),
  _Help('Começar', Icons.science_rounded, 'Qual a diferença entre Teste e Produção?', [
    'Teste (homologação): a nota vai para o ambiente de testes do Governo e NÃO vale como nota fiscal nem gera imposto.',
    'Produção: a nota vale de verdade, aparece para a prefeitura e gera ISS.',
    'Para trocar: Configurações › Ambiente › escolha e clique em SALVAR CONFIGURAÇÕES.',
  ], tip: 'As notas de teste aparecem com a etiqueta TESTE na lista.', keywords: ['homologacao', 'producao', 'teste', 'ambiente', 'valendo']),

  // ── Emitir ─────────────────────────────────────────────────────────────
  _Help('Emissão', Icons.receipt_long_rounded, 'Como emitir uma nota?', [
    'Abra Notas Fiscais › Notas e clique em EMITIR NOTA.',
    'Procure e escolha o cliente (ele precisa ter CPF ou CNPJ no cadastro).',
    'Digite o valor do serviço e confira a data de competência (dia do serviço).',
    'Confira a descrição; se quiser, preencha a potência (kWp), o nº do contrato e o endereço da instalação.',
    'Marque "ISS retido" só se o cliente for reter o imposto.',
    'Clique em EMITIR e espere: em alguns segundos aparece "Nota nº … emitida".',
  ], tip: 'O nome, endereço e e-mail do cliente vêm do cadastro em Clientes. Corrija lá antes de emitir.', keywords: ['emitir', 'nova nota', 'gerar', 'faturar', 'emissao']),
  _Help('Emissão', Icons.picture_as_pdf_rounded, 'Como baixar o PDF (DANFSe) e o XML?', [
    'Na lista de notas, ache a nota emitida.',
    'Clique em PDF para baixar a nota em PDF (DANFSe), pronta para mandar ao cliente.',
    'Clique em XML para baixar o arquivo XML (o contador costuma pedir).',
  ], tip: 'O PDF é gerado pelo Governo. Se não vier na hora, espere um minuto e tente de novo.', keywords: ['pdf', 'xml', 'danfse', 'baixar', 'download', 'imprimir', 'enviar cliente']),
  _Help('Emissão', Icons.help_outline_rounded, 'A nota ficou "Sem resposta" ou "Enviando…". E agora?', [
    'Não emita de novo logo de cara: a nota pode ter saído.',
    'Clique em Consultar na nota.',
    'Se constar no Governo, ela vira "Emitida" sozinha.',
    'Se não constar, ela vira "Recusada" e você pode emitir de novo.',
  ], keywords: ['sem resposta', 'travou', 'enviando', 'consultar', 'demorou', 'timeout']),
  _Help('Emissão', Icons.edit_note_rounded, 'Errei um dado na nota. Dá para editar?', [
    'Nota fiscal emitida não pode ser editada.',
    'Cancele a nota errada (veja "Como cancelar uma nota?").',
    'Corrija o dado (no cadastro do cliente ou na hora de emitir) e emita uma nova.',
  ], keywords: ['editar', 'corrigir', 'errei', 'alterar', 'mudar']),

  // ── Cancelar ───────────────────────────────────────────────────────────
  _Help('Cancelamento', Icons.block_rounded, 'Como cancelar uma nota?', [
    'Na lista de notas, ache a nota com status Emitida.',
    'Clique em Cancelar.',
    'Escolha o motivo: erro na emissão, serviço não prestado ou outros.',
    'Escreva a explicação (pelo menos 15 letras), por exemplo: "Valor do serviço informado errado".',
    'Clique em CANCELAR NOTA e espere a mensagem "Nota cancelada".',
  ], tip: 'Cada prefeitura tem um prazo para cancelar sem pedir autorização. Passou do prazo, o Governo pode recusar: aí o cancelamento é pedido na prefeitura.', keywords: ['cancelar', 'cancelamento', 'anular', 'desfazer', 'estornar']),
  _Help('Cancelamento', Icons.error_outline_rounded, 'O cancelamento foi recusado. O que fazer?', [
    'Leia a mensagem vermelha: ela diz o motivo do Governo.',
    'Se for prazo vencido, o cancelamento tem que ser pedido direto na prefeitura.',
    'Se for outro erro, tente de novo em alguns minutos ou fale com o suporte do TAOS mandando a mensagem.',
  ], keywords: ['cancelamento recusado', 'nao cancela', 'prazo']),

  // ── Erros ──────────────────────────────────────────────────────────────
  _Help('Erros comuns', Icons.report_problem_rounded, 'E0116 ou E0120: inscrição municipal', [
    'E0116: a prefeitura exige a inscrição municipal. Vá em Configurações, preencha a inscrição e LIGUE "Enviar a inscrição municipal na nota".',
    'E0120: a prefeitura NÃO aceita a inscrição na nota. DESLIGUE "Enviar a inscrição municipal na nota".',
    'Salve e emita de novo.',
  ], keywords: ['e0116', 'e0120', 'inscricao municipal', 'im']),
  _Help('Erros comuns', Icons.report_problem_rounded, 'E0160: regime do Simples não confere', [
    'O regime que você escolheu (Simples, MEI ou não optante) não bate com o cadastro da Receita.',
    'Confira com o contador e corrija em Configurações › Regime.',
  ], keywords: ['e0160', 'simples', 'mei', 'regime', 'optante']),
  _Help('Erros comuns', Icons.report_problem_rounded, 'E0312 ou E0310: código do serviço', [
    'E0310: foi usado um CNAE. Use o código de tributação nacional de 6 números (ex.: 140601).',
    'E0312: a prefeitura não liberou esse código. Pergunte ao contador qual código a prefeitura aceita e troque em Configurações › Serviço.',
  ], keywords: ['e0312', 'e0310', 'codigo servico', 'ctribnac', 'cnae']),
  _Help('Erros comuns', Icons.report_problem_rounded, 'E0039 ou aviso de "cidade fora do sistema nacional"', [
    'A sua cidade ainda não emite pelo sistema nacional (usa sistema próprio da prefeitura).',
    'Fale com o suporte do TAOS: vamos habilitar outro caminho para a sua cidade.',
  ], keywords: ['e0039', 'cidade', 'prefeitura', 'sistema proprio', 'nao funciona', 'atencao']),
  _Help('Erros comuns', Icons.report_problem_rounded, 'E0084: CNPJ não está no cadastro nacional', [
    'O Governo não achou o CNPJ da empresa no cadastro desse ambiente.',
    'No ambiente de teste, alguns CNPJs precisam ser cadastrados antes pela prefeitura ou pelo emissor nacional.',
    'Fale com o contador ou com o suporte do TAOS.',
  ], keywords: ['e0084', 'cnpj', 'cadastro nacional', 'cnc']),
  _Help('Erros comuns', Icons.lock_clock_rounded, 'Senha do certificado incorreta ou certificado vencido', [
    'Senha incorreta: confira com quem emitiu o certificado (cuidado com maiúsculas/minúsculas) e envie de novo.',
    'Vencido: compre/renove o certificado A1 e envie o arquivo novo em Configurações.',
  ], keywords: ['senha', 'vencido', 'expirado', 'certificado invalido']),
];

/// Aba "Ajuda" das Notas Fiscais: passo a passo com busca rápida.
class NfseHelpTab extends StatefulWidget {
  const NfseHelpTab({super.key});

  @override
  State<NfseHelpTab> createState() => _NfseHelpTabState();
}

class _NfseHelpTabState extends State<NfseHelpTab> {
  final _q = TextEditingController();
  String _cat = 'Todas';

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final q = normCity(_q.text);
    final cats = ['Todas', ...{for (final i in _items) i.category}];
    final list = _items.where((i) {
      if (_cat != 'Todas' && i.category != _cat) return false;
      if (q.isEmpty) return true;
      final hay = normCity('${i.question} ${i.steps.join(' ')} ${i.tip ?? ''} ${i.keywords.join(' ')}');
      return q.split(' ').every(hay.contains);
    }).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search_rounded),
          hintText: 'Busque sua dúvida: cancelar, certificado, PDF, E0116…',
          suffixIcon: _q.text.isEmpty
              ? null
              : IconButton(onPressed: () => setState(_q.clear), icon: const Icon(Icons.close_rounded)),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in cats)
          ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
      ]),
      const SizedBox(height: 10),
      Expanded(
        child: list.isEmpty
            ? Center(
                child: Text('Nada encontrado. Tente outra palavra ou fale com o suporte do TAOS.',
                    style: AppTheme.font(color: p.muted)))
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final h = list[i];
                  return Container(
                    decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        initiallyExpanded: q.isNotEmpty && list.length <= 2,
                        leading: Icon(h.icon, color: AppColors.primary),
                        title: Text(h.question, style: AppTheme.font(fontWeight: FontWeight.w700, color: p.text)),
                        subtitle: Text(h.category, style: AppTheme.font(fontSize: 11.5, color: p.muted)),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        children: [
                          for (var s = 0; s < h.steps.length; s++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.13), shape: BoxShape.circle),
                                  child: Text('${s + 1}', style: AppTheme.font(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(h.steps[s], style: AppTheme.font(fontSize: 13.5, color: p.text))),
                              ]),
                            ),
                          if (h.tip != null)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                  color: AppColors.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Icon(Icons.lightbulb_rounded, size: 16, color: AppColors.accent),
                                const SizedBox(width: 8),
                                Expanded(child: Text(h.tip!, style: AppTheme.font(fontSize: 12.5, color: p.text))),
                              ]),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}
