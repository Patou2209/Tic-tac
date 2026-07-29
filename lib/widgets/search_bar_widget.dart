import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class TicTacSearchBar extends StatefulWidget {
  final bool isCompact;
  const TicTacSearchBar({super.key, this.isCompact = false});

  @override
  State<TicTacSearchBar> createState() => _TicTacSearchBarState();
}

class _TicTacSearchBarState extends State<TicTacSearchBar> {
  final TextEditingController _controller = TextEditingController();
  String _selectedLocation = 'Tout le pays';

  final List<String> _locations = [
    'Tout le pays',
    'Abidjan',
    'Bouaké',
    'Daloa',
    'San-Pédro',
    'Yamoussoukro',
    'Korhogo',
    'Man',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isCompact) {
      return _buildCompactSearch();
    }
    return _buildFullSearch();
  }

  Widget _buildCompactSearch() {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          const Icon(Icons.search, color: AppColors.textSecondary, size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _controller,
              decoration: const InputDecoration(
                hintText: 'Rechercher...',
                hintStyle: TextStyle(color: AppColors.textLight, fontSize: 14),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFullSearch() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Keyword row
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: 'Que cherchez-vous ?',
                      hintStyle: TextStyle(color: AppColors.textLight, fontSize: 15),
                      prefixIcon: Icon(Icons.search, color: AppColors.primaryGreen, size: 22),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                    ),
                    style: const TextStyle(fontSize: 15, color: AppColors.textPrimary),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 1, color: AppColors.divider),
          // Location + Button row
          Row(
            children: [
              const SizedBox(width: 14),
              const Icon(Icons.location_on_outlined, color: AppColors.primaryGreen, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedLocation,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                    ),
                    icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.textSecondary, size: 18),
                    items: _locations.map((loc) => DropdownMenuItem(
                      value: loc,
                      child: Text(loc),
                    )).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedLocation = val);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.all(6.0),
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.search, size: 18),
                    label: const Text('Rechercher'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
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
