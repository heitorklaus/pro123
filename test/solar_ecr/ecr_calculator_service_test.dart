import 'package:flutter_test/flutter_test.dart';
import 'package:mavis/solar_ecr/data/ecr_distributors_seed.dart';
import 'package:mavis/solar_ecr/domain/models/ecr_models.dart';
import 'package:mavis/solar_ecr/domain/services/ecr_calculator_service.dart';

void main() {
  group('EcrDistributorsSeed', () {
    test('Contém todas as 103 distribuidoras da ANEEL', () {
      expect(EcrDistributorsSeed.defaultTariffs.length, 103);
    });
  });

  group('EcrCalculatorService - Casos Obrigatórios (Seção 8.2)', () {
    test('1. ECR desligado retorna 0 e mantém cálculo idêntico', () {
      final resolved = EcrCalculatorService.resolveEcrPerKwh(
        enabled: false,
        source: EcrValueSource.auto,
        factor: 0.524,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd2,
        year: 2027,
      );
      expect(resolved.ecrPerKwh, 0.0);

      final sim = EcrCalculatorService.simulateProposal(
        consumoKwh: 1000,
        autoconsumoKwh: 400,
        availableCreditsKwh: 600,
        tarifaCheia: 1.19,
        fioBEfetivo: 0.2475,
        ecrPerKwh: resolved.ecrPerKwh,
      );
      expect(sim.comSolar, 148.50);
    });

    test('2. Energisa MT, GD II, 2027, fator 52,4% => Base 0,34799 e ECR 0,18235', () {
      final resolved = EcrCalculatorService.resolveEcrPerKwh(
        enabled: true,
        source: EcrValueSource.auto,
        factor: 0.524,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd2,
        year: 2027,
      );
      expect(resolved.baseEcr, closeTo(0.34799, 0.00002));
      expect(resolved.ecrPerKwh, closeTo(0.18235, 0.00002));
    });

    test('3. Energisa MT, GD II, 2026 => ECR 0', () {
      final resolved = EcrCalculatorService.resolveEcrPerKwh(
        enabled: true,
        source: EcrValueSource.auto,
        factor: 0.524,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd2,
        year: 2026,
      );
      expect(resolved.ecrPerKwh, 0.0);
    });

    test('4. Energisa MT, GD I => isenta (ECR 0)', () {
      final resolved = EcrCalculatorService.resolveEcrPerKwh(
        enabled: true,
        source: EcrValueSource.auto,
        factor: 0.524,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd1,
        year: 2027,
      );
      expect(resolved.isExempt, isTrue);
      expect(resolved.ecrPerKwh, 0.0);
    });

    test('5. Fator 0% => ECR 0; Fator 100% => ECR igual à base', () {
      final zero = EcrCalculatorService.resolveEcrPerKwh(
        enabled: true,
        source: EcrValueSource.auto,
        factor: 0.0,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd2,
        year: 2027,
      );
      expect(zero.ecrPerKwh, 0.0);

      final full = EcrCalculatorService.resolveEcrPerKwh(
        enabled: true,
        source: EcrValueSource.auto,
        factor: 1.0,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd2,
        year: 2027,
      );
      expect(full.ecrPerKwh, closeTo(full.baseEcr, 0.00001));
    });

    test('6. ECR manual 0,21 usa 0,21 sem multiplicar por 52,4%', () {
      final manual = EcrCalculatorService.resolveEcrPerKwh(
        enabled: true,
        source: EcrValueSource.manual,
        factor: 0.524,
        manualValuePerKwh: 0.21,
        distributorCnpj: '03467321000199',
        generationClass: EcrGenerationClass.gd2,
        year: 2027,
      );
      expect(manual.ecrPerKwh, 0.21);
    });

    test('7 & 8. Simulação Proposta: Consumo 1000, A=400, Q=600, T=1.19, F=0.2475, E=0.21091', () {
      final comEcr = EcrCalculatorService.simulateProposal(
        consumoKwh: 1000,
        autoconsumoKwh: 400,
        availableCreditsKwh: 600,
        tarifaCheia: 1.19,
        fioBEfetivo: 0.2475,
        ecrPerKwh: 0.21091,
      );
      expect(comEcr.comSolar, 275.05);
      expect(comEcr.semSolar, 1190.00);
      expect(comEcr.economiaPercent, 76.89);

      final semEcr = EcrCalculatorService.simulateProposal(
        consumoKwh: 1000,
        autoconsumoKwh: 400,
        availableCreditsKwh: 600,
        tarifaCheia: 1.19,
        fioBEfetivo: 0.2475,
        ecrPerKwh: 0.0,
      );
      expect(semEcr.comSolar, 148.50);
    });

    test('9. Q = 0 => ECR 0', () {
      final res = EcrCalculatorService.simulateProposal(
        consumoKwh: 400,
        autoconsumoKwh: 400,
        availableCreditsKwh: 600,
        tarifaCheia: 1.19,
        fioBEfetivo: 0.2475,
        ecrPerKwh: 0.21091,
      );
      expect(res.compensatedKwh, 0.0);
      expect(res.ecrAmountRs, 0.0);
    });

    test('10. Módulo de Créditos Solar (Seção 5.5): 4 cenários idênticos', () {
      final semEcr = EcrCalculatorService.simulateCredits(
        compensatedKwh: 2000,
        tarifaCheia: 1.19,
        desagioFraction: 0.20,
        fioBEfetivo: 0.22,
        ecrPerKwh: 0.0,
        absorber: EcrAbsorber.eu,
      );
      expect(semEcr.semSolar, 2380.00);
      expect(semEcr.pagoConcessionariaRs, 440.00);
      expect(semEcr.minhaReceitaRs, 1464.00);
      expect(semEcr.totalClienteRs, 1904.00);
      expect(semEcr.economiaClienteRs, 476.00);
      expect(semEcr.descontoRealPercent, 20.00);

      final euAbsorvo = EcrCalculatorService.simulateCredits(
        compensatedKwh: 2000,
        tarifaCheia: 1.19,
        desagioFraction: 0.20,
        fioBEfetivo: 0.22,
        ecrPerKwh: 0.21,
        absorber: EcrAbsorber.eu,
      );
      expect(euAbsorvo.pagoConcessionariaRs, 860.00);
      expect(euAbsorvo.minhaReceitaRs, 1044.00);
      expect(euAbsorvo.totalClienteRs, 1904.00);
      expect(euAbsorvo.economiaClienteRs, 476.00);
      expect(euAbsorvo.descontoRealPercent, 20.00);

      final divido50 = EcrCalculatorService.simulateCredits(
        compensatedKwh: 2000,
        tarifaCheia: 1.19,
        desagioFraction: 0.20,
        fioBEfetivo: 0.22,
        ecrPerKwh: 0.21,
        absorber: EcrAbsorber.dividir,
        myShareFraction: 0.5,
      );
      expect(divido50.pagoConcessionariaRs, 860.00);
      expect(divido50.minhaReceitaRs, 1254.00);
      expect(divido50.totalClienteRs, 2114.00);
      expect(divido50.economiaClienteRs, 266.00);
      expect(divido50.descontoRealPercent, 11.18);

      final clienteAbsorve = EcrCalculatorService.simulateCredits(
        compensatedKwh: 2000,
        tarifaCheia: 1.19,
        desagioFraction: 0.20,
        fioBEfetivo: 0.22,
        ecrPerKwh: 0.21,
        absorber: EcrAbsorber.cliente,
      );
      expect(clienteAbsorve.pagoConcessionariaRs, 860.00);
      expect(clienteAbsorve.minhaReceitaRs, 1464.00);
      expect(clienteAbsorve.totalClienteRs, 2324.00);
      expect(clienteAbsorve.economiaClienteRs, 56.00);
      expect(clienteAbsorve.descontoRealPercent, 2.35);
    });

    test('11. Conta mínima Grupo B: R=100, T=1.00, F=0.20, E=0.10, disp 50 kWh', () {
      final minBill = EcrCalculatorService.simulateProposal(
        consumoKwh: 100,
        autoconsumoKwh: 0,
        availableCreditsKwh: 100,
        tarifaCheia: 1.00,
        fioBEfetivo: 0.20,
        ecrPerKwh: 0.10,
        availabilityKwh: 50,
      );
      expect(minBill.compensatedKwh, 62.5);
      expect(minBill.ecrAmountRs, 6.25);
      expect(minBill.comSolar, 56.25);
    });
  });
}
