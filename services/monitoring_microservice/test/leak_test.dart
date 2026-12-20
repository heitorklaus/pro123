import 'package:monitoring_microservice/firestore_admin.dart';
import 'package:monitoring_microservice/crypto_box.dart';
void main() async {
  print('fb configured: ${FirestoreAdmin.isConfigured}');
  try { await FirestoreAdmin.get('x/y'); } catch (e) { print('fb error: $e'); }
  try { await CryptoBox.encrypt('a'); } catch (e) { print('key error: $e'); }
}
