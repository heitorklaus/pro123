import 'dart:io';
import 'package:monitoring_microservice/adapters/adapter.dart';
import 'package:monitoring_microservice/adapters/growatt.dart';
import 'package:monitoring_microservice/crypto_box.dart';

void main() async {
  // conversões
  assert(powerToKw('1.25 kW') == 1.25);
  assert(powerToKw('350 W') == 0.35);
  assert(powerToKw(1500, defaultUnit: 'w') == 1.5);
  assert(energyToKwh('1.2 MWh') == 1200);
  assert(energyToKwh('500 Wh') == 0.5);
  assert(energyToKwh('12,5 kWh') == 12.5);
  print('units ok');
  print('growatt hash: ${GrowattAdapter.hashPassword('123456')}');
  if (Platform.environment['MONITORING_ENCRYPTION_KEY'] != null) {
    final enc = await CryptoBox.encrypt('senha-secreta');
    final dec = await CryptoBox.decrypt(enc);
    print('crypto roundtrip: ${dec == 'senha-secreta'} (${enc.substring(0, 12)}...)');
  }
}
