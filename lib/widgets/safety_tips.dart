import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Conseils de sécurité (accueil et fiche annonce).
void showSafetyTips(BuildContext context) {
  const tips = [
    (
      Icons.place_outlined,
      'Rencontrez le vendeur dans un lieu public et fréquenté, de jour.'
    ),
    (
      Icons.search_rounded,
      'Inspectez l\'article avant de payer : état, fonctionnement, papiers.'
    ),
    (
      Icons.money_off_rounded,
      'N\'envoyez jamais d\'argent (Mobile Money ou autre) avant d\'avoir reçu l\'article.'
    ),
    (
      Icons.badge_outlined,
      'Pour un véhicule ou un logement, vérifiez les documents d\'identité et de propriété.'
    ),
    (
      Icons.verified_outlined,
      'Privilégiez les vendeurs certifiés (badge bleu).'
    ),
    (
      Icons.report_gmailerrorred_rounded,
      'Méfiez-vous des prix trop bas et des vendeurs trop pressés : signalez l\'annonce.'
    ),
  ];
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Row(children: [
              Icon(Icons.security_outlined, color: AppColors.primaryGreen),
              SizedBox(width: 8),
              Text('Transactez en sécurité',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 14),
            for (final t in tips)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(t.$1, size: 20, color: AppColors.primaryGreen),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t.$2,
                          style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textSecondary,
                              height: 1.4)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
