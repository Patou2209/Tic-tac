import 'package:flutter/material.dart';
import '../models/ad_model.dart';
import '../theme/app_theme.dart';

class AdCard extends StatefulWidget {
  final AdModel ad;
  final VoidCallback? onTap;
  const AdCard({super.key, required this.ad, this.onTap});

  @override
  State<AdCard> createState() => _AdCardState();
}

class _AdCardState extends State<AdCard> {
  bool _fav = false;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.hardEdge,
      elevation: 1.5,
      shadowColor: Colors.black.withValues(alpha: 0.07),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image ─────────────────────────────────────────────────────
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Image.network(
                    widget.ad.imageUrl,
                    fit: BoxFit.cover,
                    loadingBuilder: (_, child, progress) {
                      if (progress == null) return child;
                      return Container(
                        color: const Color(0xFFF0F0F0),
                        child: const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryGreen,
                            ),
                          ),
                        ),
                      );
                    },
                    errorBuilder: (_, __, ___) => Container(
                      color: const Color(0xFFF0F0F0),
                      child: const Center(
                        child: Icon(Icons.image_not_supported_outlined,
                            color: AppColors.textLight, size: 32),
                      ),
                    ),
                  ),
                ),
                // badges — top-left
                Positioned(
                  top: 7,
                  left: 7,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.ad.isTopAd)
                        _Badge('TOP', AppColors.badgeTopAd),
                      if (widget.ad.isUrgent) ...[
                        const SizedBox(height: 3),
                        _Badge('URGENT', AppColors.badgeUrgent),
                      ],
                      if (widget.ad.isAvailableOnline) ...[
                        const SizedBox(height: 3),
                        _Badge('EN LIGNE', AppColors.badgeOnline),
                      ],
                    ],
                  ),
                ),
                // fav — top-right
                Positioned(
                  top: 5,
                  right: 5,
                  child: GestureDetector(
                    onTap: () => setState(() => _fav = !_fav),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.88),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Icon(
                        _fav
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: _fav ? Colors.red : AppColors.textLight,
                        size: 17,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // ── Content ───────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // title
                  Text(
                    widget.ad.title,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      height: 1.35,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  // price
                  Text(
                    widget.ad.priceDisplay,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryGreen,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  // location row
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined,
                          size: 11, color: AppColors.textLight),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          widget.ad.location,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textLight),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  // time + verified row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(children: [
                        const Icon(Icons.access_time_outlined,
                            size: 11, color: AppColors.textLight),
                        const SizedBox(width: 3),
                        Text(widget.ad.timeAgo,
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textLight)),
                      ]),
                      if (widget.ad.isVerified)
                        Row(children: const [
                          Icon(Icons.verified_rounded,
                              size: 13, color: AppColors.badgeVerified),
                          SizedBox(width: 2),
                          Text('Vérifié',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.badgeVerified,
                                  fontWeight: FontWeight.w600)),
                        ]),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── tiny badge ─────────────────────────────────────────────────────
class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.4),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
