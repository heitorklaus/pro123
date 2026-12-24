import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/utils/file_upload_guard.dart';
import '../../auth/domain/models/user_model.dart';
import '../../solar_designer/data/services/satellite_map_service.dart';
import '../data/homologation_ai_service.dart';
import '../data/homologation_repository.dart';
import '../domain/homologation_calc.dart';
import '../domain/homologation_models.dart';
import 'widgets/homolog_ui.dart';
import 'widgets/satellite_pin_map.dart';

/// Assistente rápido: importa RG/CNH, fatura e cotação com IA e preenche tudo.
class ProjectWizardPage extends StatefulWidget {
  final UserModel user;
  final HomologationProject? project;
  const ProjectWizardPage({super.key, required this.user, this.project});

  static Future<void> open(BuildContext context, UserModel user, {HomologationProject? project}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectWizardPage(user: user, project: project)));

  @override
  State<ProjectWizardPage> createState() => _ProjectWizardPageState();
}

class _ProjectWizardPageState extends State<ProjectWizardPage> {
  final _repo = HomologationRepository.instance;
  late HomologationProject _p;
  int _step = 0;
  int _rev = 0; // força os campos a reler os valores depois da IA
  bool _saving = false;
  bool _importing = false;
  final List<({String name, String kind, String status})> _imported = [];
  final List<({String kind, String name, Uint8List bytes})> _pendingUploads = [];
  bool _specsFromDatasheet = false;

  static const _steps = ['Importar', 'Titular e UC', 'Endereço', 'Padrão', 'Kit', 'Enviar'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _p = widget.project ??
        HomologationProject(
          companyId: widget.user.effectiveCompanyId,
          requesterUid: widget.user.uid,
          requesterName: widget.user.name,
          createdAt: now,
          updatedAt: now,
        );
  }

  bool get _readOnly =>
      widget.project != null &&
      widget.project!.status != HomologationStatus.rascunho &&
      widget.project!.status != HomologationStatus.pendencia &&
      !widget.user.isAdmin;

  void _set(String key, dynamic value) => setState(() => _p = _p.merge({key: value}));

  Future<String> _ensureSaved() async {
    final id = await _repo.saveProject(_p);
    if (_p.id.isEmpty) _p = HomologationProject.fromMap(_p.toMap(), id);
    // envia os anexos que a IA leu antes do projeto existir
    while (_pendingUploads.isNotEmpty) {
      final f = _pendingUploads.removeAt(0);
      final file = await _repo.uploadFile(
        companyId: _p.companyId,
        projectId: id,
        kind: f.kind,
        fileName: f.name,
        bytes: f.bytes,
        uploadedBy: widget.user.uid,
      );
      _p = _p.merge({'files': [..._p.files.map((e) => e.toMap()), file.toMap()]});
    }
    return id;
  }

  Future<void> _saveDraft({bool quiet = true}) async {
    if (_readOnly) return;
    setState(() => _saving = true);
    try {
      await _ensureSaved();
      if (!quiet && mounted) snack(context, 'Rascunho salvo.');
    } catch (e) {
      if (mounted) snack(context, 'Não foi possível salvar: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Recebe todos os arquivos de uma vez; a IA descobre o que é cada um e preenche o projeto.
  Future<void> _importAll() async {
    final files = await FileUploadGuard.pickValidatedFiles(context, allowMultiple: true);
    if (files.isEmpty || !mounted) return;
    setState(() {
      _importing = true;
      for (final f in files) {
        _imported.add((name: f.name, kind: '', status: 'Identificando…'));
      }
    });
    final start = _imported.length - files.length;
    void mark(int i, String kind, String status) {
      if (!mounted) return;
      setState(() => _imported[start + i] = (name: files[i].name, kind: kind, status: status));
    }

    // 1) identifica todos os arquivos
    final kinds = List<String>.filled(files.length, 'outro');
    await Future.wait([
      for (var i = 0; i < files.length; i++)
        HomologationAiService.classify(files[i].bytes, files[i].extension).then((k) {
          kinds[i] = k;
          mark(i, k, 'Lendo…');
        }).catchError((_) {
          mark(i, 'outro', 'Lendo…');
        }),
    ]);

    // 2) lê na ordem: documento, fatura, cotação (um não apaga o outro)
    const order = ['documento', 'fatura', 'cotacao', 'imovel', 'outro'];
    final idx = List.generate(files.length, (i) => i)..sort((x, y) => order.indexOf(kinds[x]).compareTo(order.indexOf(kinds[y])));
    var filled = 0;
    for (final i in idx) {
      final f = files[i];
      final kind = kinds[i];
      try {
        Map<String, dynamic> data = {};
        if (kind == 'documento') data = await HomologationAiService.readHolderDocument(f.bytes, f.extension);
        if (kind == 'fatura') data = await HomologationAiService.readEnergyBill(f.bytes, f.extension);
        if (kind == 'cotacao') data = await HomologationAiService.readKitQuote(f.bytes, f.extension);
        if (data.remove('_specsFromDatasheet') == true) _specsFromDatasheet = true;
        data.removeWhere((k, v) => v == null || (v is String && v.trim().isEmpty));
        if (kind == 'fatura' && _p.holderName.isNotEmpty) {
          data.remove('holderName');
          data.remove('holderType');
          if (_p.holderDocument.isNotEmpty) data.remove('holderDocument');
        }
        if (kind == 'documento') {
          for (final k in ['street', 'number', 'neighborhood', 'city', 'state', 'zipCode']) {
            if ('${_p.toMap()[k] ?? ''}'.isNotEmpty) data.remove(k);
          }
        }
        filled += data.length;
        if (!mounted) return;
        setState(() {
          _p = _p.merge(data);
          _rev++;
          _pendingUploads.add((kind: kind, name: f.name, bytes: f.bytes));
        });
        mark(i, kind, data.isEmpty ? 'Anexado' : '${data.length} campos preenchidos');
      } catch (e) {
        _pendingUploads.add((kind: kind, name: f.name, bytes: f.bytes));
        mark(i, kind, 'Anexado (a IA não conseguiu ler)');
      }
    }
    if (_p.latitude == null && (_p.zipCode.isNotEmpty || _p.city.isNotEmpty)) await _findCoordinates(silent: true);
    if (!mounted) return;
    setState(() => _importing = false);
    snack(context, filled > 0 ? 'Prontinho! $filled campos preenchidos. Confira nas próximas etapas.' : 'Arquivos anexados.');
  }

  Future<void> _findCoordinates({bool silent = false}) async {
    final q = _p.zipCode.isNotEmpty
        ? _p.zipCode
        : [_p.street, _p.number, _p.city, _p.state].where((s) => s.isNotEmpty).join(', ');
    if (q.isEmpty) {
      if (!silent) snack(context, 'Preencha o CEP ou o endereço primeiro.', error: true);
      return;
    }
    try {
      final g = await SatelliteMapService.searchAddress(q);
      if (g == null) {
        if (!silent && mounted) snack(context, 'Endereço não encontrado. Digite as coordenadas.', error: true);
        return;
      }
      setState(() {
        _p = _p.merge({'latitude': g.latitude, 'longitude': g.longitude});
        _rev++;
      });
      if (!silent && mounted) snack(context, 'Coordenadas encontradas. Confira no Google Maps se o pino está no telhado.');
    } catch (e) {
      if (!silent && mounted) snack(context, 'Erro ao buscar: $e', error: true);
    }
  }

  Future<void> _attach(String kind) async {
    final files = await FileUploadGuard.pickValidatedFiles(context, allowMultiple: true);
    if (files.isEmpty || !mounted) return;
    setState(() => _saving = true);
    try {
      final id = await _ensureSaved();
      for (final f in files) {
        final file = await _repo.uploadFile(
          companyId: _p.companyId,
          projectId: id,
          kind: kind,
          fileName: f.name,
          bytes: f.bytes,
          uploadedBy: widget.user.uid,
        );
        _p = _p.merge({'files': [..._p.files.map((e) => e.toMap()), file.toMap()]});
      }
      if (mounted) snack(context, 'Arquivo anexado.');
    } catch (e) {
      if (mounted) snack(context, 'Falha ao anexar: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submit() async {
    final errors = HomologationCalc.checks(_p).where((c) => c.isError).toList();
    if (errors.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Há pontos a corrigir'),
          content: Text('${errors.map((e) => '• ${e.message}').join('\n')}\n\nQuer enviar mesmo assim? O engenheiro vai revisar.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Corrigir')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enviar assim')),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _saving = true);
    try {
      final id = await _ensureSaved();
      await _repo.submitProject(id);
      if (!mounted) return;
      snack(context, 'Projeto enviado ao engenheiro!');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) snack(context, 'Falha ao enviar: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ───────────────────────── Campos

  Widget _text(String key, String label, {String? hint, TextInputType? kb, int lines = 1, double? width}) {
    final v = _p.toMap()[key];
    final w = TextFormField(
      key: ValueKey('$key-$_rev'),
      initialValue: v == null || v == 0 || v == 0.0 ? '' : '$v'.replaceAll(RegExp(r'\.0$'), ''),
      readOnly: _readOnly,
      keyboardType: kb,
      maxLines: lines,
      decoration: InputDecoration(labelText: label, hintText: hint, isDense: true, border: const OutlineInputBorder()),
      onChanged: (s) {
        final cur = _p.toMap()[key];
        dynamic val = s.trim();
        if (key == 'latitude' || key == 'longitude') {
          val = double.tryParse(s.trim().replaceAll(',', '.'));
        } else if (cur is int) {
          val = int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0;
        } else if (cur is double || kb == TextInputType.number) {
          val = double.tryParse(s.replaceAll(',', '.')) ?? 0.0;
        }
        _p = _p.merge({key: val});
      },
      onEditingComplete: () => setState(() {}),
    );
    return width == null ? w : SizedBox(width: width, child: w);
  }

  Widget _drop<T>(String key, String label, Map<T, String> options, {double? width}) {
    final cur = _p.toMap()[key] as T?;
    final w = DropdownButtonFormField<T>(
      key: ValueKey('$key-$_rev'),
      initialValue: options.containsKey(cur) ? cur : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
      items: options.entries.map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value))).toList(),
      onChanged: _readOnly ? null : (v) => _set(key, v),
    );
    return width == null ? w : SizedBox(width: width, child: w);
  }

  Widget _yesNo(String key, String label) {
    final p = MonPalette(context);
    final v = _p.toMap()[key] == true;
    return SizedBox(
      width: 300,
      child: Row(children: [
        Expanded(child: Text(label, style: AppTheme.font(fontSize: 13, color: p.text))),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('Sim')), ButtonSegment(value: false, label: Text('Não'))],
          selected: {v},
          showSelectedIcon: false,
          onSelectionChanged: _readOnly ? null : (s) => _set(key, s.first),
        ),
      ]),
    );
  }

  Widget _wrap(List<Widget> children) => Wrap(spacing: 12, runSpacing: 14, children: children);

  // ───────────────────────── Etapas

  Widget _stepImport() {
    final p = MonPalette(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: HomologCard(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text('Deixe que a gente preenche para você',
                  style: AppTheme.font(fontSize: 18, fontWeight: FontWeight.w800, color: p.text)),
            ),
          ]),
          const SizedBox(height: 14),
          Text(
            'Para agilizar, mande de uma vez todos os arquivos que você tiver do cliente. '
            'A IA descobre o que é cada um e deixa o formulário prontinho, é só conferir.',
            style: AppTheme.font(fontSize: 14, color: p.text),
          ),
          const SizedBox(height: 10),
          Text('Pode mandar: RG ou CNH (ou cartão CNPJ), fatura de energia, cotação ou pedido do kit, '
              'datasheets e comprovante do imóvel. PDF ou foto legível.',
              style: AppTheme.font(fontSize: 12, color: p.textSec)),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: _importing || _readOnly ? null : _importAll,
              icon: _importing
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.upload_file_rounded),
              label: Text(_importing ? 'Lendo os arquivos…' : (_imported.isEmpty ? 'Importar arquivos' : 'Importar mais arquivos')),
            ),
          ),
          if (_imported.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (final f in _imported)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  f.status.endsWith('…') ? Icons.hourglass_top_rounded : Icons.check_circle_rounded,
                  color: f.status.endsWith('…') ? AppColors.info : AppColors.success,
                ),
                title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([
                  if (f.kind.isNotEmpty) HomologationFile.kindLabels[f.kind] ?? f.kind,
                  f.status,
                ].join(' • ')),
              ),
          ],
          const SizedBox(height: 12),
          Text('Não tem os arquivos agora? Clique em "Próximo" e digite.', style: AppTheme.font(fontSize: 12, color: p.muted)),
        ]),
      ),
    );
  }

  Widget _stepHolder() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('Titular', icon: Icons.person_rounded),
        _wrap([
          _drop<String>('holderType', 'Tipo', {'person': 'Pessoa física', 'company': 'Pessoa jurídica'}, width: 200),
          _text('holderName', 'Nome / Razão social', width: 420),
          _text('holderDocument', 'CPF / CNPJ', width: 220),
          _text('holderRg', 'RG / IE', hint: '12345678-9 SSP/MT', width: 220),
          if (_p.holderType == 'company') ...[
            _text('legalRepName', 'Sócio / representante legal', width: 320),
            _text('legalRepCpf', 'CPF do representante', width: 220),
          ],
          _text('phone', 'Telefone', kb: TextInputType.phone, width: 200),
          _text('email', 'E-mail', kb: TextInputType.emailAddress, width: 280),
        ]),
        const SizedBox(height: 22),
        const SectionTitle('Unidade consumidora', icon: Icons.electric_meter_rounded),
        _wrap([
          _drop<bool>('newConnection', 'Ligação', {false: 'Ligação existente', true: 'Ligação nova'}, width: 200),
          if (!_p.newConnection) _text('ucNumber', 'Número da UC', width: 220),
          _text('distributor', 'Distribuidora', width: 280),
          _drop<String>('tariffClass', 'Classe', {
            'residencial': 'Residencial',
            'comercial': 'Comercial',
            'rural': 'Rural',
            'industrial': 'Industrial',
            'servico_publico': 'Serviço Público',
          }, width: 200),
          _yesNo('isHolderOfBill', 'O cliente é titular da fatura?'),
          _yesNo('creditCompensation', 'Vai compensar crédito em outras UCs?'),
        ]),
        if (_p.creditCompensation) ...[const SizedBox(height: 16), _beneficiaries()],
      ]);

  Widget _beneficiaries() {
    final list = [..._p.beneficiaries];
    final total = list.fold<double>(0, (a, b) => a + b.percent);
    void save(List<BeneficiaryUc> l) => _set('beneficiaries', l.map((b) => b.toMap()).toList());
    return HomologCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionTitle('UCs que recebem os créditos', subtitle: 'Soma atual: ${total.toStringAsFixed(1)}% (precisa dar 100%)'),
        for (var i = 0; i < list.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: 180,
                child: TextFormField(
                  key: ValueKey('ben-uc-$i-$_rev'),
                  initialValue: list[i].uc,
                  decoration: const InputDecoration(labelText: 'UC', isDense: true, border: OutlineInputBorder()),
                  onChanged: (s) => list[i] = BeneficiaryUc(uc: s, holder: list[i].holder, address: list[i].address, percent: list[i].percent),
                  onEditingComplete: () => save(list),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextFormField(
                  key: ValueKey('ben-h-$i-$_rev'),
                  initialValue: list[i].holder,
                  decoration: const InputDecoration(labelText: 'Titular', isDense: true, border: OutlineInputBorder()),
                  onChanged: (s) => list[i] = BeneficiaryUc(uc: list[i].uc, holder: s, address: list[i].address, percent: list[i].percent),
                  onEditingComplete: () => save(list),
                ),
              ),
              SizedBox(
                width: 110,
                child: TextFormField(
                  key: ValueKey('ben-p-$i-$_rev'),
                  initialValue: list[i].percent == 0 ? '' : list[i].percent.toString(),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '%', isDense: true, border: OutlineInputBorder()),
                  onChanged: (s) => list[i] = BeneficiaryUc(
                      uc: list[i].uc, holder: list[i].holder, address: list[i].address, percent: double.tryParse(s.replaceAll(',', '.')) ?? 0),
                  onEditingComplete: () => save(list),
                ),
              ),
              IconButton(
                onPressed: () {
                  list.removeAt(i);
                  save(list);
                  setState(() => _rev++);
                },
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
              ),
            ]),
          ),
        Row(children: [
          OutlinedButton.icon(
            onPressed: () {
              list.add(BeneficiaryUc(uc: '', percent: list.isEmpty ? 100 : 0));
              save(list);
              setState(() => _rev++);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Adicionar UC'),
          ),
          const SizedBox(width: 10),
          TextButton(onPressed: () => save(list), child: const Text('Salvar lista')),
        ]),
      ]),
    );
  }

  Widget _stepAddress() {
    final p = MonPalette(context);
    final fields = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Endereço da instalação', icon: Icons.place_rounded),
      _wrap([
        _text('zipCode', 'CEP', width: 150),
        _text('number', 'Número', width: 110),
        _text('street', 'Rua', width: 360),
        _text('neighborhood', 'Bairro', width: 240),
        _text('city', 'Cidade', width: 240),
        _text('state', 'UF', width: 80),
      ]),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: _readOnly ? null : () => _findCoordinates(),
          icon: const Icon(Icons.travel_explore_rounded),
          label: const Text('Achar o endereço no mapa'),
        ),
      ),
      const SizedBox(height: 22),
      const SectionTitle('Localização (planta de situação)', icon: Icons.satellite_alt_rounded,
          subtitle: 'Marque no mapa o centro da área dos módulos. As coordenadas entram sozinhas.'),
      _wrap([
        _text('latitude', 'Latitude', hint: '-15.643517', kb: const TextInputType.numberWithOptions(signed: true, decimal: true), width: 175),
        _text('longitude', 'Longitude', hint: '-56.130502', kb: const TextInputType.numberWithOptions(signed: true, decimal: true), width: 175),
      ]),
      if (_p.latitude != null) ...[
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => openUrl('https://www.google.com/maps/search/?api=1&query=${_p.latitude},${_p.longitude}'),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: const Text('Conferir no Google Maps'),
        ),
      ],
      const SizedBox(height: 4),
      Text('Dica: use a roda do mouse para dar zoom e arraste para mover o mapa.',
          style: AppTheme.font(fontSize: 12, color: p.muted)),
    ]);
    final map = SatellitePinMap(
      latitude: _p.latitude,
      longitude: _p.longitude,
      height: 480,
      onPick: _readOnly
          ? null
          : (lat, lng) => setState(() {
                _p = _p.merge({'latitude': lat, 'longitude': lng});
                _rev++;
              }),
    );
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 900) return Column(children: [fields, const SizedBox(height: 16), map]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 400, child: fields),
        const SizedBox(width: 20),
        Expanded(child: map),
      ]);
    });
  }

  Widget _stepEntrance() {
    final volts = HomologationCalc.voltagesByConnection[_p.connectionType] ?? const ['220/127'];
    final avail = HomologationCalc.availablePowerKw(_p);
    final p = MonPalette(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Padrão de entrada', icon: Icons.electrical_services_rounded),
      _wrap([
        _drop<String>('connectionType', 'Tipo de ligação',
            {'monofasica': 'Monofásica', 'bifasica': 'Bifásica', 'trifasica': 'Trifásica'}, width: 200),
        _drop<String>('voltage', 'Tensão (V)', {for (final v in volts) v: v}, width: 160),
        _drop<int>('breakerA', 'Disjuntor geral', {for (final b in HomologationCalc.breakers) b: '$b A'}, width: 170),
        _drop<double>('cableMm2', 'Cabo do ramal (mm²)', {for (final c in HomologationCalc.cables) c: '${HomologationCalc.fmtMm2(c)} mm²'}, width: 190),
        _drop<String>('branchType', 'Ramal', {'aereo': 'Aéreo', 'subterraneo': 'Subterrâneo'}, width: 160),
        _drop<String>('generatorConnection', 'Onde o gerador conecta', {
          'entre_padrao_quadro': 'Entre o padrão e o quadro do cliente',
          'quadro_distribuicao': 'Direto no quadro de distribuição',
        }, width: 330),
        _text('installedLoadKw', 'Carga instalada (kW)', kb: TextInputType.number, width: 180),
        _yesNo('privateTransformer', 'Transformador particular?'),
        _yesNo('groupedMetering', 'Medição agrupada?'),
        _yesNo('isExpansion', 'É ampliação de usina?'),
      ]),
      const SizedBox(height: 14),
      Text('Potência disponibilizada pelo padrão: ${avail.toStringAsFixed(1)} kW',
          style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w600, color: p.text)),
    ]);
  }

  Widget _stepKit() {
    final p = MonPalette(context);
    final layout = HomologationCalc.stringLayout(_p);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_specsFromDatasheet)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: HomologCard(
            child: Row(children: [
              const Icon(Icons.info_outline_rounded, color: AppColors.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text('A cotação não trazia os dados elétricos. A IA completou pelo datasheet do modelo: confira.',
                    style: AppTheme.font(fontSize: 12, color: p.text)),
              ),
            ]),
          ),
        ),
      const SectionTitle('Módulos', icon: Icons.grid_view_rounded),
      _wrap([
        _text('moduleBrand', 'Fabricante', width: 200),
        _text('moduleModel', 'Modelo', width: 260),
        _text('modulePowerW', 'Potência (W)', kb: TextInputType.number, width: 130),
        _text('moduleQty', 'Quantidade', kb: TextInputType.number, width: 120),
        _text('moduleVmp', 'Vmp (V)', kb: TextInputType.number, width: 110),
        _text('moduleImp', 'Imp (A)', kb: TextInputType.number, width: 110),
        _text('moduleVoc', 'Voc (V)', kb: TextInputType.number, width: 110),
        _text('moduleIsc', 'Isc (A)', kb: TextInputType.number, width: 110),
      ]),
      const SizedBox(height: 22),
      const SectionTitle('Inversor', icon: Icons.bolt_rounded),
      _wrap([
        _text('inverterBrand', 'Fabricante', width: 200),
        _text('inverterModel', 'Modelo', width: 260),
        _text('inverterPowerKw', 'Potência (kW)', kb: TextInputType.number, width: 130),
        _text('inverterQty', 'Quantidade', kb: TextInputType.number, width: 120),
        _text('inverterMaxCurrentA', 'Corrente máx. CA (A)', kb: TextInputType.number, width: 170),
        _text('inverterVoltageV', 'Tensão CA (V)', kb: TextInputType.number, width: 130),
        _text('inverterMppts', 'MPPTs', kb: TextInputType.number, width: 100),
        _text('inverterMaxDcVoltage', 'Tensão CC máx. (V)', kb: TextInputType.number, width: 160),
        _yesNo('isMicroinverter', 'É microinversor?'),
      ]),
      const SizedBox(height: 22),
      const SectionTitle('Instalação', icon: Icons.roofing_rounded),
      _wrap([
        _drop<String>('installationType', 'Tipo de instalação', {'telhado': 'Telhado', 'solo': 'Solo', 'carport': 'Carport'}, width: 200),
        _text('roofType', 'Telhado (cerâmico, metálico...)', width: 240),
        _text('kitSupplier', 'Onde o kit foi comprado', hint: 'ALDO SOLAR', width: 240),
        _text('expectedConnection', 'Previsão de ligação (mês/ano)', width: 220),
        _yesNo('hasStringBox', 'Vem com string box CC?'),
        _yesNo('hasBattery', 'Tem bateria?'),
        _yesNo('gridZero', 'Grid Zero (sem injeção)?'),
        _yesNo('alreadyInstalled', 'Já está instalado?'),
      ]),
      const SizedBox(height: 16),
      HomologCard(
        child: Wrap(spacing: 28, runSpacing: 8, children: [
          _stat('Potência dos módulos', '${_p.moduleKwp.toStringAsFixed(2)} kWp'),
          _stat('Potência do inversor', '${_p.inverterTotalKw.toStringAsFixed(1)} kW'),
          _stat('Strings', layout.modulesPerMppt.map((n) => '1x$n').join(' + ')),
          _stat('Disjuntor do inversor', '${HomologationCalc.inverterBreakerA(_p)} A'),
        ]),
      ),
    ]);
  }

  Widget _stat(String k, String v) {
    final p = MonPalette(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(k, style: AppTheme.font(fontSize: 11, color: p.textSec)),
      Text(v, style: AppTheme.font(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
    ]);
  }

  Widget _stepReview() {
    final p = MonPalette(context);
    final checks = HomologationCalc.checks(_p);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Conferência automática', icon: Icons.fact_check_rounded, subtitle: 'Regras da NDU 013 v9.0 (Energisa)'),
      if (checks.isEmpty)
        Text('Tudo certo para enviar.', style: AppTheme.font(fontSize: 13, color: AppColors.success, fontWeight: FontWeight.w600)),
      for (final c in checks)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(c.isError ? Icons.error_rounded : Icons.warning_amber_rounded,
                size: 18, color: c.isError ? AppColors.error : AppColors.warning),
            const SizedBox(width: 8),
            Expanded(child: Text(c.message, style: AppTheme.font(fontSize: 13, color: p.text))),
          ]),
        ),
      const SizedBox(height: 20),
      const SectionTitle('Anexos', icon: Icons.attach_file_rounded, subtitle: 'Fatura, documento do titular e comprovante do imóvel'),
      for (final f in [..._p.files])
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.insert_drive_file_outlined),
          title: Text(f.label),
          subtitle: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => openUrl(f.url),
          trailing: _readOnly
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () async {
                    await _repo.removeFile(_p.id, f);
                    setState(() => _p = _p.merge({'files': _p.files.where((x) => x.path != f.path).map((x) => x.toMap()).toList()}));
                  },
                ),
        ),
      for (final f in _pendingUploads)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.cloud_upload_outlined),
          title: Text(HomologationFile.kindLabels[f.kind] ?? f.kind),
          subtitle: Text('${f.name} • será enviado ao salvar'),
        ),
      if (!_readOnly)
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final k in ['fatura', 'documento', 'imovel', 'outro'])
            OutlinedButton.icon(
              onPressed: _saving ? null : () => _attach(k),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(HomologationFile.kindLabels[k]!),
            ),
        ]),
      const SizedBox(height: 20),
      _text('notes', 'Observações para o engenheiro', lines: 3),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final body = [_stepImport, _stepHolder, _stepAddress, _stepEntrance, _stepKit, _stepReview][_step]();
    final isLast = _step == _steps.length - 1;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.card,
        foregroundColor: p.text,
        title: Text(_p.holderName.isEmpty ? 'Novo projeto de homologação' : _p.holderName,
            style: AppTheme.font(fontSize: 16, fontWeight: FontWeight.w700, color: p.text)),
        actions: [
          if (!_readOnly)
            TextButton.icon(
              onPressed: _saving ? null : () => _saveDraft(quiet: false),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Rascunho'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(children: [
        Material(
          color: p.card,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              for (var i = 0; i < _steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${i + 1}. ${_steps[i]}'),
                    selected: _step == i,
                    onSelected: (_) {
                      setState(() => _step = i);
                      _saveDraft();
                    },
                  ),
                ),
            ]),
          ),
        ),
        if (_readOnly)
          Container(
            width: double.infinity,
            color: AppColors.info.withValues(alpha: 0.12),
            padding: const EdgeInsets.all(10),
            child: Text('Projeto já enviado: só leitura.', style: AppTheme.font(fontSize: 12, color: p.text)),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1300), child: body),
            ),
          ),
        ),
        Material(
          color: p.card,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                if (_step > 0)
                  OutlinedButton(onPressed: () => setState(() => _step--), child: const Text('Voltar')),
                const Spacer(),
                if (_saving) const Padding(padding: EdgeInsets.only(right: 12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                if (!isLast)
                  FilledButton(
                    onPressed: () {
                      setState(() => _step++);
                      _saveDraft();
                    },
                    child: const Text('Próximo'),
                  )
                else if (!_readOnly)
                  FilledButton.icon(
                    onPressed: _saving ? null : _submit,
                    icon: const Icon(Icons.send_rounded),
                    label: Text(widget.user.isAdmin && _p.requesterUid == widget.user.uid ? 'Salvar projeto' : 'Enviar ao engenheiro'),
                  ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
