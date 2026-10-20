import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Écran de modification du profil (photo + nom + téléphone WhatsApp).
class EditProfileScreen extends StatefulWidget {
  final String initialName;
  final String initialPhone;
  final String initialPhoto;
  const EditProfileScreen(
      {super.key,
      this.initialName = '',
      this.initialPhone = '',
      this.initialPhoto = ''});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  final ImagePicker _picker = ImagePicker();
  Uint8List? _photoBytes; // nouvelle photo sélectionnée
  bool _photoChanged = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    // Décoder la photo existante (data URI base64)
    final p = widget.initialPhoto;
    if (p.startsWith('data:image')) {
      try {
        _photoBytes = base64Decode(p.split(',').last);
      } catch (_) {}
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 70,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > 180 * 1024) {
        setState(() =>
            _error = 'Photo trop lourde. Choisissez une image plus légère.');
        return;
      }
      setState(() {
        _photoBytes = bytes;
        _photoChanged = true;
        _error = null;
      });
    } catch (_) {
      setState(
          () => _error = 'Impossible d\'ouvrir la galerie. Réessayez.');
    }
  }

  void _removePhoto() {
    setState(() {
      _photoBytes = null;
      _photoChanged = true;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Le nom ne peut pas être vide.');
      return;
    }
    if (phone.isNotEmpty && !RegExp(r'^[\d+\s-]{8,}$').hasMatch(phone)) {
      setState(() => _error = 'Numéro de téléphone invalide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? photoParam;
    if (_photoChanged) {
      photoParam = _photoBytes == null
          ? ''
          : 'data:image/jpeg;base64,${base64Encode(_photoBytes!)}';
    }
    final err = await AuthService.instance.updateProfile(
        name: name,
        phone: phone.isEmpty ? null : phone,
        photo: photoParam);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(children: [
          Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text('Profil mis à jour !')),
        ]),
        backgroundColor: AppColors.primaryGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Modifier mon profil',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Photo de profil ─────────────────────────────
              Center(
                child: Stack(
                  children: [
                    GestureDetector(
                      onTap: _pickPhoto,
                      child: CircleAvatar(
                        radius: 52,
                        backgroundColor:
                            AppColors.primaryGreen.withValues(alpha: 0.12),
                        backgroundImage: _photoBytes != null
                            ? MemoryImage(_photoBytes!)
                            : null,
                        child: _photoBytes == null
                            ? const Icon(Icons.person_rounded,
                                size: 52, color: AppColors.primaryGreen)
                            : null,
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: _pickPhoto,
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.primaryGreen,
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.camera_alt_rounded,
                              size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: _pickPhoto,
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: Text(
                      _photoBytes == null
                          ? 'Ajouter une photo de profil'
                          : 'Changer la photo',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryGreen),
                ),
              ),
              if (_photoBytes != null)
                Center(
                  child: TextButton.icon(
                    onPressed: _removePhoto,
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Supprimer la photo',
                        style: TextStyle(fontSize: 12.5)),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  ),
                ),
              const SizedBox(height: 14),
              _label('Nom complet'),
              TextField(
                controller: _nameCtrl,
                decoration: _dec('Votre nom', Icons.person_outline),
              ),
              const SizedBox(height: 16),
              _label('Téléphone (WhatsApp)'),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: _dec('0812345678', Icons.phone_outlined),
              ),
              const SizedBox(height: 8),
              const Text(
                'Ce numéro est utilisé pour vous contacter sur toutes vos annonces via WhatsApp.',
                style:
                    TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 22),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 17, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(_error!,
                            style: const TextStyle(
                                fontSize: 12.5, color: Colors.red))),
                  ]),
                ),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white))
                      : const Icon(Icons.save_rounded, size: 20),
                  label: Text(_busy ? 'Enregistrement…' : 'Enregistrer',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String txt) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(txt,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
      );

  InputDecoration _dec(String hint, IconData icon) => InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 20, color: AppColors.textLight),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.divider)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.divider)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: AppColors.primaryGreen, width: 1.8)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      );
}
