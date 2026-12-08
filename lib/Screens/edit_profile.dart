import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../services/pref_service.dart';
import '../theme/app_theme.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = true;
  bool _isSaving = false;
  String? _nameError;

  File? _imageFile;
  String? _profileImagePath;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadCurrentUserData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUserData() async {
    final name = await PrefService.getUserName();
    final email = await PrefService.getUserEmail();
    final imagePath = await PrefService.getProfileImagePath(email);

    File? imageFile;
    if (imagePath != null && imagePath.isNotEmpty) {
      final f = File(imagePath);
      if (await f.exists()) {
        imageFile = f;
      }
    }

    if (mounted) {
      setState(() {
        _nameController.text = (name != null && name.trim().isNotEmpty) ? name.trim() : 'Alex Morgan';
        _emailController.text = (email != null && email.trim().isNotEmpty) ? email.trim() : 'alex.morgan@example.com';
        _profileImagePath = imagePath;
        _imageFile = imageFile;
        _isLoading = false;
      });
    }
  }

  String get _avatarInitials {
    final text = _nameController.text.trim();
    if (text.isEmpty) return 'U';
    final parts = text.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  bool _validateInputs() {
    bool isValid = true;
    final name = _nameController.text.trim();

    setState(() {
      if (name.isEmpty) {
        _nameError = 'Please enter your full name';
        isValid = false;
      } else {
        _nameError = null;
      }
    });

    return isValid;
  }

  Future<void> _pickImageFromGallery() async {
    try {
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      // Gracefully handle cancellation: do nothing, do not crash or erase existing image
      if (pickedFile == null) return;

      // Display the selected image immediately
      if (mounted) {
        setState(() {
          _imageFile = File(pickedFile.path);
          _profileImagePath = pickedFile.path;
        });
      }

      // Persistently copy to application documents directory
      try {
        final appDir = await getApplicationDocumentsDirectory().timeout(const Duration(seconds: 1));
        final email = _emailController.text.trim().toLowerCase();
        final sanitizedEmail = email.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
        final extension = pickedFile.path.contains('.')
            ? pickedFile.path.substring(pickedFile.path.lastIndexOf('.'))
            : '.jpg';
        final fileName = 'profile_${sanitizedEmail}_${DateTime.now().millisecondsSinceEpoch}$extension';
        final persistentFile = File('${appDir.path}/$fileName');
        final bytes = await pickedFile.readAsBytes();
        await persistentFile.writeAsBytes(bytes);
        if (mounted) {
          _imageFile = persistentFile;
          _profileImagePath = persistentFile.path;
        }
      } catch (_) {
        // Keeps pickedFile.path as reliable local fallback
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to select image: ${e.toString()}'),
            backgroundColor: context.colors.danger,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;
    if (!_validateInputs()) return;

    setState(() {
      _isSaving = true;
    });

    try {
      final name = _nameController.text.trim();

      final success = await PrefService.updateUserProfile(
        name: name,
        profileImagePath: _profileImagePath,
      );

      if (!mounted) return;

      setState(() {
        _isSaving = false;
      });

      if (success) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Profile updated successfully',
              style: TextStyle(
                color: context.isDarkMode ? context.colors.background : Colors.white,
              ),
            ),
            backgroundColor: context.colors.success,
            duration: const Duration(seconds: 2),
          ),
        );

        // Refresh displayed profile information after saving
        await _loadCurrentUserData();
        if (!mounted) return;

        if (Navigator.canPop(context)) {
          Navigator.pop(context, true);
        }
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to update profile. Please try again.'),
            backgroundColor: context.colors.danger,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('An error occurred while saving profile: $e'),
          backgroundColor: context.colors.danger,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDarkMode;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top App Bar
            _buildAppBar(colors),

            // Content Form
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                      ),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Profile Picture Section
                            Center(child: _buildProfilePictureSection(colors)),
                            const SizedBox(height: 32),

                            // Card-based Form container
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(AppRadii.xl),
                                border: Border.all(color: colors.border),
                                boxShadow: isDark
                                    ? null
                                    : [
                                        BoxShadow(
                                          color: colors.shadow,
                                          blurRadius: 16,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Full Name Field
                                  Text(
                                    'Full Name',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _nameController,
                                    textCapitalization: TextCapitalization.words,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [AutofillHints.name],
                                    onSubmitted: (_) => _saveChanges(),
                                    style: TextStyle(color: colors.textPrimary),
                                    onChanged: (_) {
                                      if (_nameError != null) {
                                        setState(() => _nameError = null);
                                      } else {
                                        setState(() {});
                                      }
                                    },
                                    decoration: InputDecoration(
                                      hintText: 'Enter your full name',
                                      hintStyle: TextStyle(color: colors.textHint, fontSize: 15),
                                      prefixIcon: Icon(
                                        Icons.person_outline_rounded,
                                        color: colors.primary,
                                        size: 22,
                                      ),
                                      errorText: _nameError,
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide.none,
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide(color: colors.border, width: 1),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide(color: colors.primary, width: 1.5),
                                      ),
                                      errorBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide(color: colors.danger, width: 1),
                                      ),
                                      focusedErrorBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide(color: colors.danger, width: 1.5),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),

                                  // Email Field (Read-Only)
                                  Text(
                                    'Email',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _emailController,
                                    readOnly: true,
                                    enableInteractiveSelection: false,
                                    canRequestFocus: false,
                                    mouseCursor: SystemMouseCursors.basic,
                                    style: TextStyle(color: colors.textSecondary),
                                    decoration: InputDecoration(
                                      hintText: 'Enter your email address',
                                      hintStyle: TextStyle(color: colors.textHint, fontSize: 15),
                                      prefixIcon: Icon(
                                        Icons.mail_outline_rounded,
                                        color: colors.primary,
                                        size: 22,
                                      ),
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide.none,
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide(color: colors.border, width: 1),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(AppRadii.lg),
                                        borderSide: BorderSide(color: colors.border, width: 1),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 32),

                            // Save Changes Button
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: isDark
                                      ? null
                                      : [
                                          BoxShadow(
                                            color: colors.primary.withValues(alpha: 0.2),
                                            blurRadius: 14,
                                            offset: const Offset(0, 6),
                                          ),
                                        ],
                                ),
                                child: ElevatedButton(
                                  onPressed: _isSaving ? null : _saveChanges,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: colors.primary,
                                    foregroundColor: colors.onPrimary,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(24),
                                    ),
                                  ),
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                          ),
                                        )
                                      : const Text(
                                          'Save Changes',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(AppColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(color: colors.border, width: 1),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: colors.textPrimary,
              ),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          Text(
            'Edit Profile',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _buildProfilePictureSection(AppColors colors) {
    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: colors.primarySoft, width: 2.5),
          ),
          child: CircleAvatar(
            radius: 50,
            backgroundColor: colors.primarySoft,
            backgroundImage: _imageFile != null ? FileImage(_imageFile!) : null,
            child: _imageFile == null
                ? Text(
                    _avatarInitials,
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  )
                : null,
          ),
        ),
        Positioned(
          bottom: 2,
          right: 2,
          child: GestureDetector(
            onTap: _pickImageFromGallery,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: colors.surface, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
