import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:rental_system/modals/rental_item.dart';
import 'package:rental_system/theme/app_theme.dart';
import 'package:rental_system/utils/snackbar.dart';
import 'package:rental_system/widgets/ui.dart';
import 'dart:async';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<RentalItem> _filteredItems = [];
  List<RentalItem> _allItems = [];
  String _sortBy = 'name';
  XFile? _selectedImage;
  final ImagePicker _picker = ImagePicker();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _filteredItems = [];
    _allItems = [];
    // Debounce search input to prevent excessive rebuilds
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged() {
    // Cancel previous debounce timer
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    // Set new debounce timer for 500ms
    _debounce = Timer(const Duration(milliseconds: 500), () {
      setState(() {
        _filterAndSortItems();
      });
    });
  }

  void _filterAndSortItems() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _filteredItems = _allItems
          .where((item) => item.name.toLowerCase().contains(query))
          .toList();
      _sortItems();
    });
  }

  void _sortItems() {
    _filteredItems.sort((a, b) {
      if (_sortBy == 'name') {
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      } else if (_sortBy == 'quantity') {
        return a.quantity.compareTo(b.quantity);
      } else {
        return a.available == b.available ? 0 : (a.available ? -1 : 1);
      }
    });
  }

  Future<String?> _uploadImageToCloudinary(XFile image) async {
    print('Starting Cloudinary upload for image: ${image.path}');
    final apiKey = dotenv.env['CLOUDINARY_API_KEY']!;
    final apiSecret = dotenv.env['CLOUDINARY_API_SECRET']!;
    final cloudName = dotenv.env['CLOUDINARY_CLOUD_NAME']!;

    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final signature =
        sha1.convert(utf8.encode('timestamp=$timestamp$apiSecret')).toString();

    final uri =
        Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
    final request = http.MultipartRequest('POST', uri)
      ..fields['api_key'] = apiKey
      ..fields['timestamp'] = timestamp
      ..fields['signature'] = signature
      ..files.add(await http.MultipartFile.fromPath('file', image.path));

    try {
      final response = await request.send();
      print('Cloudinary response status: ${response.statusCode}');
      if (response.statusCode == 200) {
        final responseData = await response.stream.bytesToString();
        final jsonData = jsonDecode(responseData);
        print('Cloudinary upload successful: ${jsonData['secure_url']}');
        return jsonData['secure_url'];
      } else {
        print('Cloudinary upload failed with status: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      print('Error uploading to Cloudinary: $e');
      return null;
    }
  }

  Future<bool> _deleteImageFromCloudinary(String imageUrl) async {
    print('Deleting image from Cloudinary: $imageUrl');
    final apiKey = dotenv.env['CLOUDINARY_API_KEY']!;
    final apiSecret = dotenv.env['CLOUDINARY_API_SECRET']!;
    final cloudName = dotenv.env['CLOUDINARY_CLOUD_NAME']!;

    // Extract public_id from imageUrl (e.g., https://res.cloudinary.com/<cloud_name>/image/upload/v1234567890/<public_id>.jpg)
    final uriSegments = Uri.parse(imageUrl).pathSegments;
    final publicId =
        uriSegments.isNotEmpty ? uriSegments.last.split('.').first : null;
    if (publicId == null) {
      print('Invalid image URL, cannot extract public_id');
      return false;
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final signature = sha1
        .convert(
            utf8.encode('public_id=$publicId&timestamp=$timestamp$apiSecret'))
        .toString();

    final uri =
        Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/destroy');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'public_id': publicId,
        'api_key': apiKey,
        'timestamp': timestamp,
        'signature': signature,
      }),
    );

    print('Cloudinary delete response status: ${response.statusCode}');
    if (response.statusCode == 200) {
      print('Image deleted successfully from Cloudinary');
      return true;
    } else {
      print('Failed to delete image from Cloudinary: ${response.body}');
      return false;
    }
  }

  Future<XFile?> _pickImage() async {
    print('1. Entering _pickImage function');
    PermissionStatus status;
    if (Platform.isAndroid) {
      print('2. Platform is Android, checking API level');
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      if (androidInfo.version.sdkInt >= 33) {
        print('3. Android API >= 33, requesting READ_MEDIA_IMAGES');
        status = await Permission.photos.request();
      } else {
        print('3. Android API < 33, requesting storage permission');
        status = await Permission.storage.request();
      }
    } else {
      print('2. Platform is iOS, requesting photos permission');
      status = await Permission.photos.request();
    }

    print('4. Permission status: $status');
    if (status.isGranted) {
      print('5. Permission granted, opening image picker');
      try {
        print('6. Initializing image picker');
        final image = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
        );
        if (image != null) {
          print('7. Image selected successfully: ${image.path}');
          return image;
        } else {
          print('7. No image selected (user canceled)');
          errorSnackbarwidget.show(context, 'No image was selected');
          return null;
        }
      } catch (e) {
        print('8. Error in image picker: $e');
        errorSnackbarwidget.show(context, 'Failed to pick image: $e');
        return null;
      }
    } else if (status.isDenied) {
      print('5. Permission denied');
      errorSnackbarwidget.show(context,
          'Photo library access is required. Please enable it in settings.');
      return null;
    } else if (status.isPermanentlyDenied) {
      print('5. Permission permanently denied');
      errorSnackbarwidget.show(context,
          'Photo library access is permanently denied. Please enable it in settings.');
      return null;
    } else if (status.isRestricted || status.isLimited) {
      print('5. Permission restricted or limited');
      errorSnackbarwidget.show(context,
          'Photo library access is restricted or limited by device settings.');
      return null;
    }
    print('5. Unexpected permission status: $status');
    return null;
  }

  Future<void> _addItem(String name, int quantity, String price,
      String category, String? imageUrl) async {
    print('Adding item: $name');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      print('No user logged in');
      errorSnackbarwidget.show(context, 'Please sign in to add items');
      return;
    }
    final item = RentalItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      quantity: quantity,
      availableQuantity: quantity,
      price: price,
      imageUrl: imageUrl ?? 'https://via.placeholder.com/150',
      available: true,
      category: category,
      userId: user.uid,
    );

    try {
      await FirebaseFirestore.instance
          .collection('rental_items')
          .doc(item.id)
          .set(item.toMap());
      print('Item added to Firestore: ${item.name}');
    } catch (e) {
      print('Error adding item to Firestore: $e');
      errorSnackbarwidget.show(context, 'Error adding item: $e');
    }
  }

  Future<void> _updateItem(RentalItem item, String name, int quantity,
      String price, String category, String? imageUrl) async {
    print('Updating item: ${item.name} to new name: $name');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      print('No user logged in');
      errorSnackbarwidget.show(context, 'Please sign in to update items');
      return;
    }

    final updatedItem = RentalItem(
      id: item.id,
      name: name,
      quantity: quantity,
      availableQuantity: quantity >= item.quantity - item.availableQuantity
          ? quantity - (item.quantity - item.availableQuantity)
          : item.availableQuantity, // Preserve rented quantity
      price: price,
      imageUrl: imageUrl ?? item.imageUrl,
      available: quantity > 0,
      category: category,
      userId: user.uid,
    );

    try {
      await FirebaseFirestore.instance
          .collection('rental_items')
          .doc(item.id)
          .update(updatedItem.toMap());
      print('Item updated in Firestore: ${updatedItem.name}');
    } catch (e) {
      print('Error updating item in Firestore: $e');
      errorSnackbarwidget.show(context, 'Error updating item: $e');
    }
  }

  Future<void> _deleteItem(RentalItem item) async {
    print('Deleting item: ${item.name}');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      print('No user logged in');
      errorSnackbarwidget.show(context, 'Please sign in to delete items');
      return;
    }

    try {
      // Delete image from Cloudinary if it's not the default placeholder
      if (item.imageUrl != 'https://via.placeholder.com/150') {
        final success = await _deleteImageFromCloudinary(item.imageUrl);
        if (!success) {
          print(
              'Failed to delete image from Cloudinary, proceeding with Firestore deletion');
        }
      }

      // Delete item from Firestore
      await FirebaseFirestore.instance
          .collection('rental_items')
          .doc(item.id)
          .delete();
      print('Item deleted from Firestore: ${item.name}');
    } catch (e) {
      print('Error deleting item: $e');
      errorSnackbarwidget.show(context, 'Error deleting item: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'You are signed out',
          message: 'Sign in to view your inventory.',
          action: FilledButton(
            onPressed: () => Navigator.pushNamed(context, '/login'),
            child: const Text('Sign in'),
          ),
        ),
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddItemDialog(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add item'),
        tooltip: 'Add New Item',
      ),
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('rental_items')
              .where('userId', isEqualTo: user.uid)
              .snapshots(),
          builder: (context, snapshot) {
            final header = PageHeader(
              eyebrow: 'Inventory',
              title: 'Your stock',
              actions: [
                PopupMenuButton<String>(
                  tooltip: 'Sort',
                  icon: const Icon(Icons.swap_vert_rounded, size: 22),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.line),
                    fixedSize: const Size(44, 44),
                  ),
                  onSelected: (value) {
                    setState(() {
                      _sortBy = value;
                      _sortItems();
                    });
                  },
                  itemBuilder: (context) => [
                    for (final opt in const [
                      ('name', 'Name'),
                      ('quantity', 'Quantity'),
                      ('availability', 'Availability'),
                    ])
                      CheckedPopupMenuItem(
                        value: opt.$1,
                        checked: _sortBy == opt.$1,
                        child: Text('Sort by ${opt.$2}'),
                      ),
                  ],
                ),
              ],
              bottom: AppSearchField(
                controller: _searchController,
                hint: 'Search items',
                onClear: () {
                  _searchController.clear();
                  _filterAndSortItems();
                },
              ),
            );

            if (snapshot.connectionState == ConnectionState.waiting) {
              return Column(children: [
                header,
                const Expanded(
                    child: Center(child: CircularProgressIndicator())),
              ]);
            }
            if (snapshot.hasError) {
              print('Firestore stream error: ${snapshot.error}');
              return Column(children: [
                header,
                const Expanded(
                  child: EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'Couldn\'t load items',
                    message: 'Check your connection and try again.',
                  ),
                ),
              ]);
            }

            _allItems = (snapshot.data?.docs ?? [])
                .map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  try {
                    return RentalItem.fromMap(data);
                  } catch (e) {
                    print('Error parsing Firestore item: $e, data: $data');
                    return null;
                  }
                })
                .where((item) => item != null)
                .cast<RentalItem>()
                .toList();

            final query = _searchController.text.trim().toLowerCase();
            _filteredItems = _allItems
                .where((item) => item.name.toLowerCase().contains(query))
                .toList();
            _sortItems();

            final available = _allItems.where((i) => i.available).length;

            return Column(
              children: [
                header,
                StatStrip(stats: [
                  StatData('Items', '${_allItems.length}',
                      Icons.inventory_2_outlined, Tone.ink),
                  StatData('In stock', '$available',
                      Icons.check_circle_outline, Tone.success),
                  StatData('Out', '${_allItems.length - available}',
                      Icons.error_outline, Tone.danger),
                ]),
                Expanded(
                  child: _allItems.isEmpty
                      ? EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'No items yet',
                          message:
                              'Add the chairs, tables and equipment you rent out.',
                          action: FilledButton.icon(
                            onPressed: () => _showAddItemDialog(context),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add your first item'),
                          ),
                        )
                      : _filteredItems.isEmpty
                          ? const EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matches',
                              message: 'Try a different search term.',
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 8, 20, 100),
                              itemCount: _filteredItems.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = _filteredItems[index];
                                return _InventoryCard(
                                  item: item,
                                  onTap: () => _showItemDetailsDialog(
                                      context, item, index),
                                );
                              },
                            ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Shared form body for the add and edit item dialogs.
  Widget _itemForm({
    required TextEditingController name,
    required TextEditingController quantity,
    required TextEditingController price,
    required TextEditingController category,
    required bool isPickingImage,
    required VoidCallback onPickImage,
    String? currentImageUrl,
  }) {
    return SingleChildScrollView(
      child: FieldStack(
        children: [
          _ImagePickerTile(
            selected: _selectedImage,
            currentUrl: currentImageUrl,
            busy: isPickingImage,
            onTap: isPickingImage ? null : onPickImage,
          ),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Item name'),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: quantity,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: price,
                  decoration: const InputDecoration(
                    labelText: 'Price / unit',
                    prefixText: 'GHC ',
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
            ],
          ),
          TextField(
            controller: category,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Category',
              hintText: 'e.g. Chairs, Tableware',
            ),
          ),
        ],
      ),
    );
  }

  void _showAddItemDialog(BuildContext context) {
    final nameController = TextEditingController();
    final quantityController = TextEditingController();
    final priceController = TextEditingController();
    final categoryController = TextEditingController();
    bool isPickingImage = false;

    print('Opening add item dialog');
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            print('Building add item dialog UI');
            return AlertDialog(
              title: const Text('New item'),
              content: SizedBox(
                width: 420,
                child: _itemForm(
                  name: nameController,
                  quantity: quantityController,
                  price: priceController,
                  category: categoryController,
                  isPickingImage: isPickingImage,
                  currentImageUrl: null,
                  onPickImage: () async {
                  setDialogState(() {
                    isPickingImage = true;
                  });
                  final image = await _pickImage();
                  setDialogState(() {
                    isPickingImage = false;
                    if (image != null) _selectedImage = image;
                  });
                },
                ),
              ),
              actions: [
                TextButton(
                  child: const Text('Cancel'),
                  onPressed: () {
                    print('Cancel button pressed, clearing _selectedImage');
                    setState(() {
                      _selectedImage = null;
                    });
                    Navigator.of(context).pop();
                  },
                ),
                FilledButton(
                  child: const Text('Add item'),
                  onPressed: () async {
                    print('Add button pressed');
                    if (nameController.text.trim().isEmpty ||
                        quantityController.text.trim().isEmpty ||
                        priceController.text.trim().isEmpty ||
                        categoryController.text.trim().isEmpty) {
                      print('Validation failed: empty fields');
                      errorSnackbarwidget.show(
                          context, 'Please fill all fields');
                      return;
                    }

                    try {
                      final quantity =
                          int.parse(quantityController.text.trim());
                      print('Parsed quantity: $quantity');
                      String? imageUrl;
                      if (_selectedImage != null) {
                        print('Uploading image to Cloudinary');
                        imageUrl =
                            await _uploadImageToCloudinary(_selectedImage!);
                        if (imageUrl == null) {
                          print('Image upload failed');
                          errorSnackbarwidget.show(
                              context, 'Failed to upload image');
                          return;
                        }
                        print('Image uploaded, URL: $imageUrl');
                      }
                      print('Calling _addItem');
                      await _addItem(
                        nameController.text.trim(),
                        quantity,
                        priceController.text.trim(),
                        categoryController.text.trim(),
                        imageUrl,
                      );
                      print('Clearing _selectedImage and closing dialog');
                      setState(() {
                        _selectedImage = null;
                      });
                      Navigator.of(context).pop();
                      Snackbarwidget.show(
                          context, '${nameController.text.trim()} added!');
                    } catch (e) {
                      print('Error in add item process: $e');
                      errorSnackbarwidget.show(
                          context, 'Error adding item: $e');
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showEditItemDialog(BuildContext context, RentalItem item) {
    final nameController = TextEditingController(text: item.name);
    final quantityController =
        TextEditingController(text: item.quantity.toString());
    final priceController = TextEditingController(text: item.price);
    final categoryController = TextEditingController(text: item.category);
    bool isPickingImage = false;

    print('Opening edit item dialog for: ${item.name}');
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            print('Building edit item dialog UI');
            return AlertDialog(
              title: const Text('Edit item'),
              content: SizedBox(
                width: 420,
                child: _itemForm(
                  name: nameController,
                  quantity: quantityController,
                  price: priceController,
                  category: categoryController,
                  isPickingImage: isPickingImage,
                  currentImageUrl: item.imageUrl,
                  onPickImage: () async {
                  setDialogState(() {
                    isPickingImage = true;
                  });
                  final image = await _pickImage();
                  setDialogState(() {
                    isPickingImage = false;
                    if (image != null) _selectedImage = image;
                  });
                },
                ),
              ),
              actions: [
                TextButton(
                  child: const Text('Cancel'),
                  onPressed: () {
                    print('Cancel button pressed, clearing _selectedImage');
                    setState(() {
                      _selectedImage = null;
                    });
                    Navigator.of(context).pop();
                  },
                ),
                FilledButton(
                  child: const Text('Save changes'),
                  onPressed: () async {
                    print('Update button pressed');
                    if (nameController.text.trim().isEmpty ||
                        quantityController.text.trim().isEmpty ||
                        priceController.text.trim().isEmpty ||
                        categoryController.text.trim().isEmpty) {
                      print('Validation failed: empty fields');
                      errorSnackbarwidget.show(
                          context, 'Please fill all fields');
                      return;
                    }

                    try {
                      final quantity =
                          int.parse(quantityController.text.trim());
                      print('Parsed quantity: $quantity');
                      String? imageUrl;
                      if (_selectedImage != null) {
                        print('Uploading new image to Cloudinary');
                        imageUrl =
                            await _uploadImageToCloudinary(_selectedImage!);
                        if (imageUrl == null) {
                          print('Image upload failed');
                          errorSnackbarwidget.show(
                              context, 'Failed to upload image');
                          return;
                        }
                        print('New image uploaded, URL: $imageUrl');
                        // Delete old image if it's not the default
                        if (item.imageUrl !=
                            'https://via.placeholder.com/150') {
                          await _deleteImageFromCloudinary(item.imageUrl);
                        }
                      }
                      print('Calling _updateItem');
                      await _updateItem(
                        item,
                        nameController.text.trim(),
                        quantity,
                        priceController.text.trim(),
                        categoryController.text.trim(),
                        imageUrl,
                      );
                      print('Clearing _selectedImage and closing dialog');
                      setState(() {
                        _selectedImage = null;
                      });
                      Navigator.of(context).pop();
                      Snackbarwidget.show(
                          context, '${nameController.text.trim()} updated!');
                    } catch (e) {
                      print('Error in update item process: $e');
                      errorSnackbarwidget.show(
                          context, 'Error updating item: $e');
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showItemDetailsDialog(
      BuildContext context, RentalItem item, int index) {
    final pageContext = this.context;
    final rented = item.quantity - item.availableQuantity;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ItemThumb(
                  url: item.imageUrl,
                  width: double.infinity,
                  height: 180,
                  radius: AppRadius.lg,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: Theme.of(sheetContext).textTheme.headlineSmall,
                      ),
                    ),
                    _AvailabilityPill(available: item.available),
                  ],
                ),
                if (item.category.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(item.category,
                      style: const TextStyle(color: AppColors.textMuted)),
                ],
                const SizedBox(height: 16),
                _StockBar(item: item),
                const SizedBox(height: 8),
                DetailRow(
                  icon: Icons.sell_outlined,
                  label: 'Price per unit',
                  value: formatPrice(item.price),
                ),
                const Divider(),
                DetailRow(
                  icon: Icons.inventory_2_outlined,
                  label: 'Total quantity',
                  value: '${item.quantity}',
                ),
                const Divider(),
                DetailRow(
                  icon: Icons.check_circle_outline,
                  label: 'Available',
                  value: '${item.availableQuantity}',
                  valueColor: AppColors.success,
                ),
                const Divider(),
                DetailRow(
                  icon: Icons.local_shipping_outlined,
                  label: 'Currently rented',
                  value: '$rented',
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Delete'),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: sheetContext,
                            builder: (c) => AlertDialog(
                              title: Text('Delete ${item.name}?'),
                              content: const Text(
                                  'This removes the item and its photo. This can\'t be undone.'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(c).pop(false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.danger,
                                  ),
                                  onPressed: () => Navigator.of(c).pop(true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (confirm != true) return;
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                          await _deleteItem(item);
                          if (pageContext.mounted) {
                            Snackbarwidget.show(
                                pageContext, '${item.name} deleted');
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit'),
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _showEditItemDialog(pageContext, item);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Shows a numeric price as "GHC 5.00"; leaves other text untouched.
String formatPrice(String raw) {
  final n = double.tryParse(raw.trim());
  return n == null ? raw : 'GHC ${n.toStringAsFixed(2)}';
}

class _AvailabilityPill extends StatelessWidget {
  final bool available;
  const _AvailabilityPill({required this.available});

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: available ? 'In stock' : 'Out of stock',
      tone: available ? Tone.success : Tone.danger,
    );
  }
}

class _StockBar extends StatelessWidget {
  final RentalItem item;
  const _StockBar({required this.item});

  @override
  Widget build(BuildContext context) {
    final ratio = item.quantity <= 0
        ? 0.0
        : (item.availableQuantity / item.quantity).clamp(0.0, 1.0);
    final low = ratio < 0.2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: AppColors.fill,
            color: low ? AppColors.saffron : AppColors.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${item.availableQuantity} of ${item.quantity} available',
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _InventoryCard extends StatelessWidget {
  final RentalItem item;
  final VoidCallback onTap;
  const _InventoryCard({
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ItemThumb(url: item.imageUrl, width: 76, height: 76),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatPrice(item.price),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.category.isEmpty ? 'Uncategorised' : item.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                _StockBar(item: item),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Photo slot at the top of the add / edit item form.
class _ImagePickerTile extends StatelessWidget {
  final XFile? selected;
  final String? currentUrl;
  final bool busy;
  final VoidCallback? onTap;

  const _ImagePickerTile({
    required this.selected,
    required this.currentUrl,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Widget preview;
    if (selected != null) {
      preview = Image.file(
        File(selected!.path),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    } else if (currentUrl != null) {
      preview = ItemThumb(
        url: currentUrl!,
        width: double.infinity,
        height: double.infinity,
        radius: 0,
      );
    } else {
      preview = const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_photo_alternate_outlined,
              size: 32, color: AppColors.ink),
          SizedBox(height: 6),
          Text(
            'Add a photo',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          Text(
            'Optional',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      );
    }

    final hasImage = selected != null || currentUrl != null;
    return Material(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(AppRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 140,
          child: Stack(
            fit: StackFit.expand,
            children: [
              preview,
              if (busy)
                Container(
                  color: Colors.white70,
                  alignment: Alignment.center,
                  child: const CircularProgressIndicator(),
                ),
              if (hasImage && !busy)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.photo_camera_outlined,
                            size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Change',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
