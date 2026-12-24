import 'package:flutter_test/flutter_test.dart';
import 'package:tictac_app/services/deep_link_service.dart';

void main() {
  test('extraction de l\'identifiant depuis les liens reconnus', () {
    expect(
      DeepLinkService.adIdFrom(Uri.parse(
          'https://europe-west1-tic-tac-efc69.cloudfunctions.net/adPreview/ABC123')),
      'ABC123',
    );
    expect(
      DeepLinkService.adIdFrom(Uri.parse('tictac://annonce/XYZ789')),
      'XYZ789',
    );
    expect(DeepLinkService.adIdFrom(Uri.parse('https://exemple.com/')), isNull);
  });
}
