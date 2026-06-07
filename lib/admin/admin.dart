
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as BorderType;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dotted_border/dotted_border.dart' show DottedBorder;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

// ─────────────────────────────────────────────
//  THEME (mirrors Homepage)
// ─────────────────────────────────────────────

class _T {
  static const navy = Color(0xFF0D1B2A);
  static const ink = Color(0xFF1B2836);
  static const crimson = Color(0xFFE63946);
  static const surface = Color(0xFFF2F4F7);
  static const cardWhite = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF1A202C);
  static const textSecondary = Color(0xFF718096);
  static const success = Color(0xFF38A169);
  static const warning = Color(0xFFDD6B20);

  static const Map<String, Color> catColors = {
    'World': Color(0xFF2196F3),
    'Tech': Color(0xFF9C27B0),
    'Sports': Color(0xFF4CAF50),
    'Business': Color(0xFFFF9800),
    'Health': Color(0xFFE91E63),
    'Science': Color(0xFF00BCD4),
    'Politics': Color(0xFF607D8B),
  };

  static Color cat(String c) => catColors[c] ?? crimson;
}

// ─────────────────────────────────────────────
//  MODEL
// ─────────────────────────────────────────────

class NewsPost {
  final String id;
  final String title;
  final String description;
  final String source;
  final String author;
  final String category;
  final String imageUrl;
  final bool isBreaking;
  final DateTime publishedAt;

  NewsPost({
    required this.id,
    required this.title,
    required this.description,
    required this.source,
    required this.author,
    required this.category,
    required this.imageUrl,
    required this.isBreaking,
    required this.publishedAt,
  });

  Map<String, dynamic> toFirestore() => {
    'id': id,
    'title': title,
    'description': description,
    'source': source,
    'author': author,
    'category': category,
    'imageUrl': imageUrl,
    'isBreaking': isBreaking,
    'publishedAt': Timestamp.fromDate(publishedAt),
    'timeAgo': _formatTime(publishedAt),
  };

  static String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

// ─────────────────────────────────────────────
//  ADMIN PAGE
// ─────────────────────────────────────────────

class Adminpage extends StatefulWidget {
  const Adminpage({super.key});

  @override
  State<Adminpage> createState() => _AdminpageState();
}

class _AdminpageState extends State<Adminpage> with TickerProviderStateMixin {
  // ── Form ──────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  final _authorCtrl = TextEditingController();

  // ── Image ────────────────────────────────
  XFile? _pickedFile;
  Uint8List? _webBytes;      // web preview
  File? _mobileFile;         // mobile preview

  // ── State ────────────────────────────────
  String _selectedCategory = 'World';
  bool _isBreaking = false;
  bool _isUploading = false;
  double _uploadProgress = 0;
  String? _uploadError;
  bool _uploadSuccess = false;

  // ── Animation ────────────────────────────
  late final AnimationController _entryCtrl;
  late final AnimationController _successCtrl;
  late final Animation<double> _entryFade;
  late final Animation<Offset> _entrySlide;
  late final Animation<double> _successScale;

  final _picker = ImagePicker();
  final _uuid = const Uuid();

  static const _categories = [
    'World', 'Tech', 'Sports', 'Business', 'Health', 'Science', 'Politics',
  ];

  @override
  void initState() {
    super.initState();

    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _successCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _entryFade = CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut);
    _entrySlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut));

    _successScale = CurvedAnimation(
      parent: _successCtrl,
      curve: Curves.elasticOut,
    );

    _entryCtrl.forward();
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _successCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _sourceCtrl.dispose();
    _authorCtrl.dispose();
    super.dispose();
  }

  // ─────────────────── Image picker ────────────

  Future<void> _pickImage() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
      );
      if (file == null) return;

      if (kIsWeb) {
        final bytes = await file.readAsBytes();
        setState(() {
          _pickedFile = file;
          _webBytes = bytes;
          _mobileFile = null;
          _uploadError = null;
        });
      } else {
        setState(() {
          _pickedFile = file;
          _mobileFile = File(file.path);
          _webBytes = null;
          _uploadError = null;
        });
      }
    } catch (e) {
      setState(() => _uploadError = 'Could not pick image: $e');
    }
  }

  Future<void> _pickFromCamera() async {
    if (kIsWeb) {
      setState(() => _uploadError = 'Camera not supported on web.');
      return;
    }
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (file == null) return;
      setState(() {
        _pickedFile = file;
        _mobileFile = File(file.path);
        _webBytes = null;
        _uploadError = null;
      });
    } catch (e) {
      setState(() => _uploadError = 'Could not access camera: $e');
    }
  }

  void _removeImage() => setState(() {
    _pickedFile = null;
    _webBytes = null;
    _mobileFile = null;
  });

  // ─────────────────── Upload & Post ───────────

  Future<void> _submitPost() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pickedFile == null) {
      setState(() => _uploadError = 'Please select a cover image.');
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0;
      _uploadError = null;
      _uploadSuccess = false;
    });

    try {
      // 1 — Upload image to Firebase Storage
      final postId = _uuid.v4();
      final ext = _pickedFile!.name.split('.').last;
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('news_images/$postId.$ext');

      UploadTask uploadTask;

      if (kIsWeb) {
        uploadTask = storageRef.putData(
          _webBytes!,
          SettableMetadata(contentType: 'image/$ext'),
        );
      } else {
        uploadTask = storageRef.putFile(_mobileFile!);
      }

      // Track progress
      uploadTask.snapshotEvents.listen((snap) {
        final progress =
            snap.bytesTransferred / (snap.totalBytes == 0 ? 1 : snap.totalBytes);
        setState(() => _uploadProgress = progress);
      });

      final snapshot = await uploadTask;
      final imageUrl = await snapshot.ref.getDownloadURL();

      // 2 — Save to Firestore
      final post = NewsPost(
        id: postId,
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        source: _sourceCtrl.text.trim(),
        author: _authorCtrl.text.trim(),
        category: _selectedCategory,
        imageUrl: imageUrl,
        isBreaking: _isBreaking,
        publishedAt: DateTime.now(),
      );

      await FirebaseFirestore.instance
          .collection('articles')
          .doc(postId)
          .set(post.toFirestore());

      // 3 — Success
      setState(() {
        _isUploading = false;
        _uploadSuccess = true;
        _uploadProgress = 1.0;
      });
      _successCtrl.forward(from: 0);
      _resetForm();
    } catch (e) {
      setState(() {
        _isUploading = false;
        _uploadError = 'Upload failed: $e';
      });
    }
  }

  void _resetForm() {
    _formKey.currentState?.reset();
    _titleCtrl.clear();
    _descCtrl.clear();
    _sourceCtrl.clear();
    _authorCtrl.clear();
    setState(() {
      _pickedFile = null;
      _webBytes = null;
      _mobileFile = null;
      _selectedCategory = 'World';
      _isBreaking = false;
      _uploadProgress = 0;
    });
  }

  // ─────────────────── Build ───────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _T.surface,
      body: FadeTransition(
        opacity: _entryFade,
        child: SlideTransition(
          position: _entrySlide,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildAppBar(),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 20),
                        _buildImageUploader(),
                        const SizedBox(height: 20),
                        _buildCategorySelector(),
                        const SizedBox(height: 16),
                        _buildBreakingToggle(),
                        const SizedBox(height: 20),
                        _buildSectionLabel('Article Details'),
                        const SizedBox(height: 12),
                        _buildField(
                          controller: _titleCtrl,
                          label: 'Headline',
                          hint: 'Enter a compelling headline…',
                          icon: Icons.title_rounded,
                          maxLines: 2,
                          validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Headline is required' : null,
                        ),
                        const SizedBox(height: 12),
                        _buildField(
                          controller: _descCtrl,
                          label: 'Summary / Body',
                          hint: 'Write the article summary or full body…',
                          icon: Icons.article_outlined,
                          maxLines: 5,
                          validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Summary is required' : null,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _buildField(
                                controller: _sourceCtrl,
                                label: 'Source',
                                hint: 'e.g. Reuters',
                                icon: Icons.rss_feed_rounded,
                                validator: (v) =>
                                v == null || v.trim().isEmpty ? 'Source required' : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildField(
                                controller: _authorCtrl,
                                label: 'Author',
                                hint: 'e.g. John Doe',
                                icon: Icons.person_outline_rounded,
                                validator: (v) =>
                                v == null || v.trim().isEmpty ? 'Author required' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        if (_uploadError != null) _buildErrorBanner(),
                        if (_uploadSuccess) _buildSuccessBanner(),
                        if (_isUploading) _buildProgressBar(),
                        const SizedBox(height: 8),
                        _buildSubmitButton(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────── App Bar ─────────────────

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      pinned: true,
      backgroundColor: _T.navy,
      expandedHeight: 100,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
        onPressed: () => Navigator.maybePop(context),
      ),
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.only(left: 20, bottom: 14),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 6,
                  height: 20,
                  decoration: BoxDecoration(
                    color: _T.crimson,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Publish Article',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Text(
                'NewsFlash Admin',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.45),
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
        background: Container(
          decoration: const BoxDecoration(color: _T.navy),
          child: Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Icon(
                Icons.admin_panel_settings_rounded,
                color: Colors.white.withOpacity(0.06),
                size: 80,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────── Image Uploader ──────────

  Widget _buildImageUploader() {
    final hasImage = _pickedFile != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Cover Image', Icons.image_rounded),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: hasImage ? null : _pickImage,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: hasImage ? 200 : 160,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: hasImage ? _buildImagePreview() : _buildImagePlaceholder(),
            ),
          ),
        ),
        if (!hasImage) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _imageSourceBtn(
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery',
                  onTap: _pickImage,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _imageSourceBtn(
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  onTap: _pickFromCamera,
                  disabled: kIsWeb,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildImagePreview() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Image
        kIsWeb && _webBytes != null
            ? Image.memory(_webBytes!, fit: BoxFit.cover)
            : _mobileFile != null
            ? Image.file(_mobileFile!, fit: BoxFit.cover)
            : const SizedBox.shrink(),
        // Overlay with actions
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withOpacity(0.45), Colors.transparent],
            ),
          ),
        ),
        Positioned(
          top: 10,
          right: 10,
          child: Row(
            children: [
              _overlayBtn(
                icon: Icons.edit_rounded,
                label: 'Change',
                onTap: _pickImage,
                color: _T.navy,
              ),
              const SizedBox(width: 8),
              _overlayBtn(
                icon: Icons.delete_outline_rounded,
                label: 'Remove',
                onTap: _removeImage,
                color: _T.crimson,
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 10,
          left: 12,
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: _T.success, size: 14),
              const SizedBox(width: 5),
              Text(
                _pickedFile?.name ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImagePlaceholder() {
    return DottedBorder(

      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _T.crimson.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.add_photo_alternate_outlined,
                color: _T.crimson.withOpacity(0.7),
                size: 32,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Tap to add cover image',
              style: TextStyle(
                color: _T.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'JPG, PNG, WEBP — max 10 MB',
              style: TextStyle(color: Colors.grey.shade400, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imageSourceBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool disabled = false,
  }) {
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: disabled ? Colors.grey.shade100 : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: disabled ? Colors.grey.shade200 : _T.crimson.withOpacity(0.25),
          ),
          boxShadow: disabled
              ? []
              : [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            )
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 18,
                color: disabled ? Colors.grey.shade400 : _T.crimson),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: disabled ? Colors.grey.shade400 : _T.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _overlayBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required Color color,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.85),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 13),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                  color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── Category Selector ───────

  Widget _buildCategorySelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Category', Icons.label_rounded),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _categories.map((cat) {
            final selected = cat == _selectedCategory;
            final color = _T.cat(cat);
            return GestureDetector(
              onTap: () => setState(() => _selectedCategory = cat),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? color : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? color : color.withOpacity(0.25),
                    width: selected ? 0 : 1,
                  ),
                  boxShadow: selected
                      ? [
                    BoxShadow(
                      color: color.withOpacity(0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ]
                      : [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    )
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      const Icon(Icons.check_rounded,
                          color: Colors.white, size: 14),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      cat,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : color,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ─────────────────── Breaking Toggle ─────────

  Widget _buildBreakingToggle() {
    return GestureDetector(
      onTap: () => setState(() => _isBreaking = !_isBreaking),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _isBreaking ? _T.crimson.withOpacity(0.07) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isBreaking ? _T.crimson.withOpacity(0.4) : Colors.grey.shade200,
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: _isBreaking
                  ? _T.crimson.withOpacity(0.15)
                  : Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _isBreaking
                    ? _T.crimson
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.bolt_rounded,
                color: _isBreaking ? Colors.white : Colors.grey.shade400,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mark as Breaking News',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color:
                      _isBreaking ? _T.crimson : _T.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Article will appear at the top with a BREAKING badge',
                    style: TextStyle(
                        fontSize: 11.5, color: _T.textSecondary),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 48,
              height: 26,
              decoration: BoxDecoration(
                color: _isBreaking ? _T.crimson : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    left: _isBreaking ? 24 : 2,
                    top: 2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: Colors.black26, blurRadius: 4)
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── Text Fields ─────────────

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      validator: validator,
      style: const TextStyle(
        fontSize: 14,
        color: _T.textPrimary,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: _T.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
        prefixIcon: Icon(icon, size: 18, color: _T.crimson.withOpacity(0.7)),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _T.crimson, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 1.5),
        ),
      ),
    );
  }

  // ─────────────────── Feedback Widgets ────────

  Widget _buildErrorBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: Colors.redAccent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _uploadError ?? '',
              style: TextStyle(
                  color: Colors.red.shade700,
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _uploadError = null),
            child: Icon(Icons.close_rounded,
                color: Colors.red.shade400, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBanner() {
    return ScaleTransition(
      scale: _successScale,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFEBF8F0),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _T.success.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle_rounded,
                color: _T.success, size: 20),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Article published successfully! ✓',
                style: TextStyle(
                  color: Color(0xFF276749),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _uploadSuccess = false),
              child: Icon(Icons.close_rounded,
                  color: _T.success.withOpacity(0.6), size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _uploadProgress < 0.95
                  ? 'Uploading image…'
                  : 'Saving to Firestore…',
              style: TextStyle(
                  fontSize: 12,
                  color: _T.textSecondary,
                  fontWeight: FontWeight.w600),
            ),
            Text(
              '${(_uploadProgress * 100).toInt()}%',
              style: const TextStyle(
                  fontSize: 12,
                  color: _T.crimson,
                  fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: _uploadProgress,
            backgroundColor: Colors.grey.shade200,
            valueColor: const AlwaysStoppedAnimation(_T.crimson),
            minHeight: 6,
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  // ─────────────────── Submit Button ───────────

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: _isUploading
              ? null
              : const LinearGradient(
            colors: [Color(0xFFE63946), Color(0xFFFF6B6B)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          color: _isUploading ? Colors.grey.shade300 : null,
          boxShadow: _isUploading
              ? []
              : [
            BoxShadow(
              color: _T.crimson.withOpacity(0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _isUploading ? null : _submitPost,
            child: Center(
              child: _isUploading
                  ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Publishing…',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ],
              )
                  : const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.rocket_launch_rounded,
                      color: Colors.white, size: 18),
                  SizedBox(width: 10),
                  Text(
                    'Publish Article',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────── Helpers ─────────────────

  Widget _sectionLabel(String text, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _T.crimson),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: _T.textPrimary,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w900,
        color: _T.textPrimary,
        letterSpacing: 0.2,
      ),
    );
  }
}