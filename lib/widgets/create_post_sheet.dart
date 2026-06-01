import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geotransact_habit_tracker/providers/navigation_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class _SimpleLocation {
  final double latitude;
  final double longitude;
  _SimpleLocation(this.latitude, this.longitude);
}

class CreatePostSheet extends ConsumerStatefulWidget {
  const CreatePostSheet({super.key});

  @override
  ConsumerState<CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends ConsumerState<CreatePostSheet> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _exchangeController = TextEditingController();
  final _locationController = TextEditingController();

  List<File> _imageFiles = [];
  bool _isPosting = false;
  final _picker = ImagePicker();

  String _listingType = 'For Sale';
  String _category = 'Other';
  String _condition = 'Good';
  double _visibilityRadius = 5.0; // Default 5km
  
  Position? _currentPosition;
  bool _isScanningLocation = false;

  bool _isFlash = false; // New field for Flash Swap

  final List<String> _listingTypes = ['For Sale', 'Swap', 'Sell / Swap'];
  final List<String> _categories = [
    'Electronics',
    'Clothing',
    'Furniture',
    'Vehicles',
    'Books',
    'Sports',
    'Toys',
    'Tools',
    'Other'
  ];
  final List<String> _conditions = ['New', 'Like New', 'Good', 'Used'];

  @override
  void initState() {
    super.initState();
    _fetchAutomaticLocation();
  }

  Future<void> _fetchAutomaticLocation() async {
    setState(() => _isScanningLocation = true);
    await _getCurrentLocation();
    if (_currentPosition != null) {
      await _reverseGeocode();
    }
    if (mounted) {
      setState(() => _isScanningLocation = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _exchangeController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_imageFiles.length >= 10) return;
    
    final List<XFile> pickedFiles = await _picker.pickMultiImage();
    if (pickedFiles.isNotEmpty) {
      setState(() {
        for (var file in pickedFiles) {
          if (_imageFiles.length < 10) {
            _imageFiles.add(File(file.path));
          }
        }
      });
    }
  }

  void _removeImage(int index) {
    setState(() {
      _imageFiles.removeAt(index);
    });
  }

  Future<void> _getCurrentLocation() async {
    try {
      // 1. Try real GPS first
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      LocationPermission permission = await Geolocator.checkPermission();
      
      if (serviceEnabled && (permission == LocationPermission.whileInUse || permission == LocationPermission.always)) {
        final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
        _currentPosition = position;
        return; // Success
      }

      // 2. Fallback to IP Geolocation
      final response = await http.get(
        Uri.parse('http://ip-api.com/json/?fields=lat,lon,status'),
      ).timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success') {
          // Manual construction of a Position-like object for compatibility or just use lat/lng
          // For now, let's just store the coordinates in a simple way if we don't have Position
          // Or we can mock a Position object
          _currentPosition = Position(
            latitude: (data['lat'] as num).toDouble(),
            longitude: (data['lon'] as num).toDouble(),
            timestamp: DateTime.now(),
            accuracy: 0,
            altitude: 0,
            heading: 0,
            speed: 0,
            speedAccuracy: 0,
            altitudeAccuracy: 0,
            headingAccuracy: 0,
          );
        }
      }
    } catch (e) {
      debugPrint('Location error: $e');
    }
  }

  Future<void> _reverseGeocode() async {
    if (_currentPosition == null) return;
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?lat=${_currentPosition!.latitude}&lon=${_currentPosition!.longitude}&format=json&addressdetails=1',
      );
      final response = await http.get(url, headers: {
        'User-Agent': 'Geotransact/1.0',
      });
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final address = data['address'] as Map<String, dynamic>?;
        if (address != null) {
          final city = address['city'] ??
              address['town'] ??
              address['village'] ??
              address['municipality'] ??
              '';
          final state = address['state'] ?? '';
          final parts = <String>[
            if (city.toString().isNotEmpty) city.toString(),
            if (state.toString().isNotEmpty) state.toString(),
          ];
          _locationController.text = parts.join(', ');
        }
      }
    } catch (_) {}
  }

  Future<void> _handlePostSubmission() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a title')),
      );
      return;
    }

    setState(() => _isPosting = true);

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      List<String> imageUrls = [];

      for (var imageFile in _imageFiles) {
        final extension = p.extension(imageFile.path);
        final fileName = '${DateTime.now().millisecondsSinceEpoch}_${_imageFiles.indexOf(imageFile)}$extension';
        final path = '${user.id}/$fileName';

        await Supabase.instance.client.storage
            .from('post_images')
            .upload(path, imageFile);

        final url = Supabase.instance.client.storage
            .from('post_images')
            .getPublicUrl(path);
        imageUrls.add(url);
      }

      final imageUrl = imageUrls.isNotEmpty ? imageUrls.first : null;

      final isSale =
          _listingType == 'For Sale' || _listingType == 'Sell / Swap';
      final isSwap = _listingType == 'Swap' || _listingType == 'Sell / Swap';

      // --- SAFETY FILTER LOGIC ---
      final title = _titleController.text.trim();
      final description = _descriptionController.text.trim();
      final restrictedKeywords = [
        'baril', 'gun', 'pistol', 'ammo', 'shabu', 'droga', 'drugs', 'weed', 
        'marijuana', 'gamot', 'prescription', 'peke', 'fake', 'id', 'license', 
        'wildlife', 'hazard', 'illegal'
      ];

      bool isFlagged = false;
      String foundKeyword = '';
      final combinedText = '$title $description'.toLowerCase();
      
      for (final kw in restrictedKeywords) {
        if (combinedText.contains(kw)) {
          isFlagged = true;
          foundKeyword = kw;
          break;
        }
      }

      final status = isFlagged ? 'pending' : 'active';
      // -----------------------------

      await Supabase.instance.client.from('posts').insert({
        'user_id': user.id,
        'content': title,
        'description': description,
        'image_url': imageUrl,
        'image_urls': imageUrls,
        'is_sale': isSale,
        'is_swap': isSwap,
        'price': isSale ? double.tryParse(_priceController.text) ?? 0 : null,
        'exchange_item': isSwap ? _exchangeController.text.trim() : null,
        'category': _category,
        'condition': _condition,
        'latitude': _currentPosition?.latitude,
        'longitude': _currentPosition?.longitude,
        'location_name': _locationController.text.trim(),
        'is_flash': _isFlash,
        'expires_at': _isFlash
            ? DateTime.now()
                .add(const Duration(hours: 2))
                .toUtc()
                .toIso8601String()
            : null,
        'status': 'active',
        'approval_status': 'pending',
      });

      if (mounted) {
        final sheetContext = context;
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext context) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0091D5).withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.rate_review_rounded,
                        color: Color(0xFF0091D5),
                        size: 48,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Post Under Review',
                      style: GoogleFonts.outfit(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Your post has been submitted and is under review by campus admins.',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        color: isDark ? Colors.white70 : Colors.black54,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(sheetContext).pop();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0091D5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Awesome',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final photoUrl = user?.userMetadata?['avatar_url'];

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF0A0E21)
            : const Color(0xFFF9FAFC),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1E263D)
                  : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox.shrink(),
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.blue.withOpacity(0.1),
                  backgroundImage:
                      photoUrl != null ? NetworkImage(photoUrl) : null,
                  child: photoUrl == null
                      ? const Text('M',
                          style: TextStyle(
                              color: Color(0xFF0091D5),
                              fontWeight: FontWeight.bold))
                      : null,
                ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Create Listing',
                    style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Photos
                  Text('Photos',
                      style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white
                              : Colors.black87)),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 100,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _imageFiles.length + (_imageFiles.length < 10 ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _imageFiles.length) {
                          // Add Button
                          return GestureDetector(
                            onTap: _pickImage,
                            child: Container(
                              width: 100,
                              height: 100,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white.withOpacity(0.05)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                    color: Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white10
                                        : Colors.black12),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.add_photo_alternate_outlined, color: Colors.grey),
                                  Text('Add (${_imageFiles.length}/10)',
                                      style: GoogleFonts.outfit(color: Colors.grey, fontSize: 10)),
                                ],
                              ),
                            ),
                          );
                        }

                        // Thumbnail
                        return Stack(
                          children: [
                            Container(
                              width: 100,
                              height: 100,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(15),
                                image: DecorationImage(
                                  image: FileImage(_imageFiles[index]),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            Positioned(
                              top: 5,
                              right: 15,
                              child: GestureDetector(
                                onTap: () => _removeImage(index),
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.close, color: Colors.white, size: 14),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Title
                  _buildLabel('Title *'),
                  _buildTextField(_titleController, 'What are you selling?'),
                  const SizedBox(height: 20),

                  // Description
                  _buildLabel('Description'),
                  _buildTextField(
                      _descriptionController, 'Describe your item...',
                      maxLines: 4),
                  const SizedBox(height: 20),

                  // Listing Type and Price/Exchange
                  Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Listing Type'),
                            _buildDropdown(_listingType, _listingTypes,
                                (val) => setState(() => _listingType = val!)),
                          ],
                        ),
                      ),
                      if (_listingType == 'For Sale' ||
                          _listingType == 'Sell / Swap') ...[
                        const SizedBox(width: 15),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('Price (₱)'),
                              _buildTextField(_priceController, '0.00',
                                  keyboardType: TextInputType.number),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),

                  if (_listingType == 'Swap' ||
                      _listingType == 'Sell / Swap') ...[
                    _buildLabel('What do you want in exchange?'),
                    _buildTextField(_exchangeController,
                        'e.g., iPhone, laptop, bicycle...'),
                    const SizedBox(height: 20),
                  ],

                  // Category and Condition
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Category'),
                            _buildDropdown(_category, _categories,
                                (val) => setState(() => _category = val!)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Condition'),
                            _buildDropdown(_condition, _conditions,
                                (val) => setState(() => _condition = val!)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Location
                  _buildLabel('Location Name'),
                  _buildTextField(
                    _locationController,
                    'e.g., Downtown, Campus, Mall',
                    prefixIcon: const Icon(Icons.location_on_outlined,
                        size: 20, color: Colors.grey),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.gps_fixed,
                          size: 12,
                          color: _currentPosition != null
                              ? Colors.green
                              : Colors.black38),
                      const SizedBox(width: 4),
                      Text(
                          _currentPosition != null
                              ? 'GPS location detected'
                              : 'Detecting GPS location...',
                          style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? Colors.white38
                                  : Colors.black38)),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Visibility Radius Slider
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildLabel('Visibility Radius'),
                      Text(
                        '${_visibilityRadius.toInt()} km',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0091D5),
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: const Color(0xFF0091D5),
                      inactiveTrackColor: const Color(0xFF0091D5).withOpacity(0.2),
                      thumbColor: const Color(0xFF0091D5),
                      overlayColor: const Color(0xFF0091D5).withOpacity(0.1),
                    ),
                    child: Slider(
                      value: _visibilityRadius,
                      min: 1.0,
                      max: 10.0,
                      divisions: 9,
                      label: '${_visibilityRadius.toInt()} km',
                      onChanged: (val) {
                        setState(() {
                          _visibilityRadius = val;
                        });
                      },
                    ),
                  ),
                  Text(
                    'Your item will be visible to users within this radius.',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 20),


                  // Flash Swap Toggle
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: _isFlash
                          ? Colors.redAccent.withOpacity(0.1)
                          : (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white.withOpacity(0.05)
                              : Colors.black.withOpacity(0.03)),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: _isFlash ? Colors.redAccent : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.bolt_rounded,
                                color: _isFlash ? Colors.redAccent : Colors.grey,
                                size: 24),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Flash Swap',
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: _isFlash
                                        ? Colors.redAccent
                                        : (Theme.of(context).brightness ==
                                                Brightness.dark
                                            ? Colors.white
                                            : Colors.black87),
                                  ),
                                ),
                                Text(
                                  'Expires in 2 hours',
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Switch(
                          value: _isFlash,
                          onChanged: (val) => setState(() => _isFlash = val),
                          activeColor: Colors.redAccent,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),

                  // Publish Button
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: _isPosting ? null : _handlePostSubmission,
                      child: _isPosting
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Publish Listing'),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),


        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        text,
        style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white
                : Colors.black87),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint,
      {int maxLines = 1,
      TextInputType keyboardType = TextInputType.text,
      Widget? prefixIcon}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2D3548) : const Color(0xFFF1F3F6),
        borderRadius: BorderRadius.circular(15),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        style: GoogleFonts.outfit(
            fontSize: 16, color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.outfit(
              color: isDark ? Colors.white38 : Colors.black38, fontSize: 16),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: InputBorder.none,
          prefixIcon: prefixIcon,
        ),
      ),
    );
  }

  Widget _buildDropdown(
      String value, List<String> items, Function(String?) onChanged) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2D3548) : const Color(0xFFF1F3F6),
        borderRadius: BorderRadius.circular(15),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: isDark ? const Color(0xFF1E263D) : Colors.white,
          style: GoogleFonts.outfit(
              fontSize: 16, color: isDark ? Colors.white : Colors.black87),
          onChanged: onChanged,
          items: items.map((String item) {
            return DropdownMenuItem<String>(
              value: item,
              child: Text(item),
            );
          }).toList(),
        ),
      ),
    );
  }


}
