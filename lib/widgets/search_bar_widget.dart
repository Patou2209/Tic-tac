import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/ad_model.dart';
import 'drc_flag.dart';

class TicTacSearchBar extends StatefulWidget {
  final bool isCompact;
  final void Function(String query, String city)? onSearch;
  const TicTacSearchBar({super.key, this.isCompact = false, this.onSearch});

  @override
  State<TicTacSearchBar> createState() => _TicTacSearchBarState();
}

class _TicTacSearchBarState extends State<TicTacSearchBar> {
  final TextEditingController _controller = TextEditingController();
  String _selectedCity = kDefaultCity;

  void _submit() {
    widget.onSearch?.call(_controller.text.trim(), _selectedCity);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.isCompact ? _buildCompact() : _buildFull();

  // ── Compact version (inside AppBar when scrolled) ──────────────────────────
  Widget _buildCompact() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          Icon(Icons.search,
              color: Colors.white.withValues(alpha: 0.8), size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'Rechercher une annonce…',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 13,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              style: const TextStyle(fontSize: 13, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // ── Full search card ───────────────────────────────────────────────────────
  Widget _buildFull() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // ── keyword row ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                const SizedBox(width: 10),
                Icon(Icons.search,
                    color: AppColors.primaryGreen.withValues(alpha: 0.8),
                    size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _submit(),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Que cherchez-vous ?',
                      hintStyle:
                          TextStyle(color: AppColors.textLight, fontSize: 15),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 16),
                    ),
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                // Clear button
                if (_controller.text.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() => _controller.clear()),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.close,
                          size: 18, color: AppColors.textLight),
                    ),
                  ),
              ],
            ),
          ),

          Container(height: 1, color: AppColors.divider),

          // ── location + CTA row ───────────────────────────────────────────
          Row(
            children: [
              const SizedBox(width: 14),
              const Icon(Icons.location_on,
                  color: AppColors.primaryGreen, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedCity,
                    isDense: true,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    icon: const SizedBox.shrink(),
                    items: rdcCities
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedCity = v);
                    },
                  ),
                ),
              ),
              // flag-like country chip
              Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    const DrcFlag(width: 20, height: 13),
                    const SizedBox(width: 4),
                    const Text(
                      'RDC',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: SizedBox(
                  height: 42,
                  child: ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentOrange,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.search, size: 16),
                        SizedBox(width: 5),
                        Text(
                          'Chercher',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
