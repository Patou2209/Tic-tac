import 'package:flutter_test/flutter_test.dart';
import 'package:tictac_app/services/settings_service.dart';

/// Les écrans dépendent de Firebase, qui n'est pas disponible en test.
/// On vérifie donc la logique métier pure, celle qui décide des montants
/// réellement crédités aux membres.
void main() {
  group('Packs de recharge', () {
    test('le total additionne le montant payé et le bonus offert', () {
      const pack = TopUpPackConfig(amount: 10, bonus: 1);
      expect(pack.total, 11);
      expect(pack.label, '10 \$');
      expect(pack.bonusLabel, '+ 1 \$ offert');
      expect(pack.totalLabel, '11 \$');
    });

    test('un pack sans bonus n\'affiche aucune mention', () {
      const pack = TopUpPackConfig(amount: 5);
      expect(pack.total, 5);
      expect(pack.bonusLabel, '');
    });

    test('les packs configurés sont triés par montant croissant', () {
      final list = TopUpPackConfig.listFrom([
        {'amount': 20, 'bonus': 3},
        {'amount': 2, 'bonus': 0},
        {'amount': 10, 'bonus': 1},
      ]);
      expect(list.map((p) => p.amount).toList(), [2, 10, 20]);
    });

    test('une configuration vide ou invalide retombe sur les défauts', () {
      expect(TopUpPackConfig.listFrom(null), kDefaultTopUpPacks);
      expect(TopUpPackConfig.listFrom([]), kDefaultTopUpPacks);
      expect(
          TopUpPackConfig.listFrom([
            {'amount': 0},
            {'amount': -5},
            'invalide',
          ]),
          kDefaultTopUpPacks);
    });

    test('un bonus négatif est ignoré plutôt que de réduire le crédit', () {
      final list = TopUpPackConfig.listFrom([
        {'amount': 10, 'bonus': -4},
      ]);
      expect(list.single.bonus, 0);
      expect(list.single.total, 10);
    });
  });

  group('Paramètres', () {
    test('les packs survivent à un aller-retour Firestore', () {
      const settings = AppSettings(topUpPacks: [
        TopUpPackConfig(amount: 7, bonus: 2),
      ]);
      final relu = AppSettings.fromMap(settings.toMap());
      expect(relu.topUpPacks.single.amount, 7);
      expect(relu.topUpPacks.single.bonus, 2);
      expect(relu.topUpPacks.single.total, 9);
    });
  });
}
