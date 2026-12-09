import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:rental_system/modals/rental.dart';
import 'package:rental_system/modals/clients.dart';
import 'package:rental_system/modals/rental_item.dart';
import 'package:rental_system/theme/app_theme.dart';
import 'package:rental_system/utils/snackbar.dart';
import 'package:rental_system/widgets/ui.dart';

class AddRentalScreen extends StatefulWidget {
  const AddRentalScreen({super.key});

  @override
  State<AddRentalScreen> createState() => _AddRentalScreenState();
}

class _AddRentalScreenState extends State<AddRentalScreen> {
  final TextEditingController _clientSearchController = TextEditingController();
  final TextEditingController _itemSearchController = TextEditingController();
  Client? _selectedClient;
  Map<String, int> _selectedQuantities = {};
  List<Client> _filteredClients = [];
  List<RentalItem> _filteredItems = [];
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 1));
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _clientSearchController.addListener(_onClientSearchChanged);
    _itemSearchController.addListener(_onItemSearchChanged);
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await _filterClients('', user.uid);
      await _filterItems('', user.uid);
    }
  }

  void _onClientSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _filterClients(_clientSearchController.text, user.uid);
      }
    });
  }

  void _onItemSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _filterItems(_itemSearchController.text, user.uid);
      }
    });
  }

  @override
  void dispose() {
    _clientSearchController.removeListener(_onClientSearchChanged);
    _itemSearchController.removeListener(_onItemSearchChanged);
    _clientSearchController.dispose();
    _itemSearchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Authentication required',
          message: 'Please sign in to manage rentals.',
          action: FilledButton.icon(
            icon: const Icon(Icons.login_rounded),
            label: const Text('Sign in'),
            onPressed: () => Navigator.pushNamed(context, '/login'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: _buildAppBar(),
      bottomNavigationBar: _buildSaveButton(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepCard(
                step: 1,
                title: 'Client',
                done: _selectedClient != null,
                summary: _selectedClient?.name,
                children: [
                  _buildClientSearchField(user.uid),
                  const SizedBox(height: 10),
                  _buildClientList(user.uid),
                ],
              ),
              const SizedBox(height: 14),
              _StepCard(
                step: 2,
                title: 'Items',
                done: _selectedQuantities.isNotEmpty,
                summary: _selectedQuantities.isEmpty
                    ? null
                    : '${_selectedQuantities.length} selected',
                children: [
                  _buildItemSearchField(user.uid),
                  const SizedBox(height: 10),
                  _buildItemList(user.uid),
                ],
              ),
              const SizedBox(height: 14),
              _StepCard(
                step: 3,
                title: 'Rental period',
                done: true,
                summary: _rentalDaysLabel,
                children: [_buildDatePickers()],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _rentalDaysLabel {
    final d = _endDate.difference(_startDate).inDays.clamp(1, 100000);
    return '$d day${d == 1 ? '' : 's'}';
  }

  AppBar _buildAppBar() => AppBar(
        title: const Text('New rental'),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      );

  Widget _buildClientSearchField(String userId) => AppSearchField(
        controller: _clientSearchController,
        hint: 'Search clients',
        onClear: () {
          setState(() {
            _clientSearchController.clear();
            _filterClients('', userId);
          });
        },
      );

  Widget _buildItemSearchField(String userId) => AppSearchField(
        controller: _itemSearchController,
        hint: 'Search available items',
        onClear: () {
          setState(() {
            _itemSearchController.clear();
            _filterItems('', userId);
          });
        },
      );

  Future<void> _filterClients(String query, String userId) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('clients')
          .where('userId', isEqualTo: userId)
          .get();
      setState(() {
        _filteredClients = snapshot.docs
            .map((doc) => Client.fromMap(doc.data()..['id'] = doc.id))
            .where((client) =>
                client.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
      });
    } catch (e) {
      /*  ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading clients: $e')),
      ); */
      errorSnackbarwidget.show(context, 'Error loading clients: $e');
    }
  }

  Future<void> _filterItems(String query, String userId) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('rental_items')
          .where('userId', isEqualTo: userId)
          .where('available', isEqualTo: true)
          .get();
      setState(() {
        _filteredItems = snapshot.docs
            .map((doc) => RentalItem.fromMap(doc.data()..['id'] = doc.id))
            .where(
                (item) => item.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
      });
    } catch (e) {
      /*   ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading items: $e')),
      ); */
      errorSnackbarwidget.show(context, 'Error loading items: $e');
    }
  }

  Widget _listShell({required Widget child}) => Container(
        constraints: const BoxConstraints(maxHeight: 240),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      );

  Widget _emptyList(String text) => Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted),
        ),
      );

  Widget _buildClientList(String userId) => _listShell(
        child: _filteredClients.isEmpty
            ? _emptyList('No clients found')
            : ListView.separated(
                shrinkWrap: true,
                itemCount: _filteredClients.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final client = _filteredClients[index];
                  final selected = _selectedClient?.id == client.id;
                  return Material(
                    color: selected ? AppColors.inkTint : Colors.transparent,
                    child: InkWell(
                      onTap: () => setState(() => _selectedClient = client),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            InitialsAvatar(name: client.name, size: 38),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    client.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    client.phone.isNotEmpty
                                        ? client.phone
                                        : client.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 150),
                              child: selected
                                  ? const Icon(Icons.check_circle_rounded,
                                      key: ValueKey('on'),
                                      color: AppColors.ink)
                                  : const Icon(Icons.radio_button_unchecked,
                                      key: ValueKey('off'),
                                      color: AppColors.line),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      );

  Widget _buildItemList(String userId) => _listShell(
        child: _filteredItems.isEmpty
            ? _emptyList('No available items found')
            : ListView.separated(
                shrinkWrap: true,
                itemCount: _filteredItems.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final item = _filteredItems[index];
                  final isSelected = _selectedQuantities[item.id] != null &&
                      _selectedQuantities[item.id]! > 0;
                  return Container(
                    color: isSelected ? AppColors.inkTint : null,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        ItemThumb(
                          url: item.imageUrl,
                          width: 44,
                          height: 44,
                          radius: AppRadius.sm,
                          fallbackIcon: _getItemIcon(item.category),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '${item.availableQuantity} available · GHC ${item.price}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isSelected)
                          QuantitySelector(
                            value: _selectedQuantities[item.id] ?? 1,
                            max: item.availableQuantity,
                            onChanged: (value) {
                              setState(() {
                                _selectedQuantities[item.id] = value;
                              });
                            },
                            onRemove: () {
                              setState(() {
                                _selectedQuantities.remove(item.id);
                              });
                            },
                          )
                        else
                          IconButton.filledTonal(
                            tooltip: 'Add',
                            icon: const Icon(Icons.add_rounded),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.inkTint,
                              foregroundColor: AppColors.ink,
                            ),
                            onPressed: item.availableQuantity > 0
                                ? () {
                                    setState(() {
                                      _selectedQuantities[item.id] = 1;
                                    });
                                  }
                                : null,
                          ),
                      ],
                    ),
                  );
                },
              ),
      );

  IconData _getItemIcon(String? category) {
    switch (category?.toLowerCase()) {
      case 'electronics':
        return Icons.devices;
      case 'tools':
        return Icons.build;
      case 'vehicle':
        return Icons.directions_car;
      case 'furniture':
        return Icons.chair;
      default:
        return Icons.category_outlined;
    }
  }

  Widget _buildDatePickers() => Row(
        children: [
          Expanded(
            child: _buildDatePicker(
              label: 'Start',
              date: _startDate,
              onDateSelected: (date) => setState(() {
                _startDate = date;
                if (_endDate.isBefore(_startDate)) {
                  _endDate = _startDate.add(const Duration(days: 1));
                }
              }),
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.arrow_forward_rounded,
                size: 18, color: AppColors.textFaint),
          ),
          Expanded(
            child: _buildDatePicker(
              label: 'End',
              date: _endDate,
              onDateSelected: (date) => setState(() => _endDate = date),
              firstDate: _startDate,
              lastDate: DateTime.now().add(const Duration(days: 365)),
            ),
          ),
        ],
      );

  Widget _buildDatePicker({
    required String label,
    required DateTime date,
    required Function(DateTime) onDateSelected,
    required DateTime firstDate,
    required DateTime lastDate,
  }) =>
      Material(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date.isBefore(firstDate) ? firstDate : date,
              firstDate: firstDate,
              lastDate: lastDate,
            );
            if (picked != null && picked != date) {
              onDateSelected(picked);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('EEE, d MMM').format(date),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _buildSaveButton() {
    final units = _selectedQuantities.values.fold(0, (a, b) => a + b);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedClient?.name ?? 'No client selected',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '$units unit${units == 1 ? '' : 's'} · $_rentalDaysLabel',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submitRental,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Create rental'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitRental() async {
    if (_formKey.currentState == null || !_formKey.currentState!.validate()) {
      /*  ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all required fields')),
      ); */
      errorSnackbarwidget.show(context, 'Please fill all required fields');
      return;
    }

    if (_selectedClient == null) {
      /*  ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a client')),
      ); */
      errorSnackbarwidget.show(context, 'Please select a client');
      return;
    }

    if (_selectedQuantities.isEmpty) {
      /*  ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one item')),
      ); */
      errorSnackbarwidget.show(context, 'Please select at least one item');
      return;
    }

    if (_endDate.isBefore(_startDate)) {
      /*  ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End date cannot be before start date')),
      ); */
      errorSnackbarwidget.show(context, 'End date cannot be before start date');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final user = FirebaseAuth.instance.currentUser!;
      final batch = FirebaseFirestore.instance.batch();
      double totalAmount = 0;

      // Fetch selected items to calculate total amount and validate quantities
      final itemDocs = await Future.wait(
        _selectedQuantities.keys.map((itemId) => FirebaseFirestore.instance
            .collection('rental_items')
            .doc(itemId)
            .get()),
      );

      for (var doc in itemDocs) {
        if (doc.exists) {
          final item = RentalItem.fromMap(doc.data()!);
          final quantity = _selectedQuantities[doc.id]!;
          if (quantity > item.availableQuantity) {
            throw Exception('Insufficient quantity for ${item.name}');
          }
          final price = double.tryParse(item.price) ?? 0.0;
          totalAmount += price * quantity;
          batch.update(
            FirebaseFirestore.instance.collection('rental_items').doc(doc.id),
            {
              'availableQuantity': item.availableQuantity - quantity,
              'quantity': item.quantity, // Preserve original quantity
            },
          );
        } else {
          throw Exception('Item ${doc.id} not found');
        }
      }

      // Create a single rental record per item
      for (var entry in _selectedQuantities.entries) {
        final itemId = entry.key;
        final quantity = entry.value;
        final itemDoc = itemDocs.firstWhere((doc) => doc.id == itemId);
        final item = RentalItem.fromMap(itemDoc.data()!);
        final itemTotal = (double.tryParse(item.price) ?? 0.0) * quantity;
        final rentalDays =
            _endDate.difference(_startDate).inDays.clamp(1, double.infinity);
        final rental = Rental(
          id: FirebaseFirestore.instance.collection('rentals').doc().id,
          userId: user.uid,
          clientId: _selectedClient!.id,
          itemId: itemId,
          quantity: quantity,
          startDate: _startDate,
          endDate: _endDate,
          totalAmount: (itemTotal * rentalDays).toStringAsFixed(2),
          status: _startDate.isAfter(DateTime.now())
              ? RentalStatus.upcoming
              : RentalStatus.active,
          //  createdAt: DateTime.now(),
        );

        batch.set(
          FirebaseFirestore.instance.collection('rentals').doc(rental.id),
          rental.toMap(),
        );
      }

      // Commit the batch
      await batch.commit();

      /*    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rental created successfully!')),
      );
 */
      Snackbarwidget.show(context, 'Rental created successfully!');
      // Clear form and reset state
      setState(() {
        _selectedClient = null;
        _selectedQuantities.clear();
        _clientSearchController.clear();
        _itemSearchController.clear();
        _startDate = DateTime.now();
        _endDate = DateTime.now().add(const Duration(days: 1));
        _filterClients('', user.uid);
        _filterItems('', user.uid);
      });

      // Navigate back to RentalsScreen
      Navigator.pop(context);
    } catch (e) {
      /*   ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error creating rental: $e')),
      ); */

      errorSnackbarwidget.show(context, 'Error creating rental: $e');
    } finally {
      setState(() => _isSubmitting = false);
    }
  }
}

class QuantitySelector extends StatelessWidget {
  final int value;
  final int max;
  final Function(int) onChanged;
  final VoidCallback? onRemove;

  const QuantitySelector({
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, VoidCallback? onTap, String tip) => IconButton(
          tooltip: tip,
          icon: Icon(icon, size: 18),
          onPressed: onTap,
          style: IconButton.styleFrom(
            foregroundColor: AppColors.ink,
            padding: EdgeInsets.zero,
            minimumSize: const Size(34, 34),
            fixedSize: const Size(34, 34),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          value > 1 || onRemove == null
              ? btn(Icons.remove_rounded,
                  value > 1 ? () => onChanged(value - 1) : null, 'Less')
              : btn(Icons.delete_outline_rounded, onRemove, 'Remove'),
          SizedBox(
            width: 28,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          btn(Icons.add_rounded,
              value < max ? () => onChanged(value + 1) : null, 'More'),
        ],
      ),
    );
  }
}

/// Numbered section on the new rental form.
class _StepCard extends StatelessWidget {
  final int step;
  final String title;
  final bool done;
  final String? summary;
  final List<Widget> children;

  const _StepCard({
    required this.step,
    required this.title,
    required this.done,
    required this.children,
    this.summary,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done ? AppColors.ink : AppColors.fill,
                    shape: BoxShape.circle,
                  ),
                  child: done
                      ? const Icon(Icons.check_rounded,
                          size: 16, color: Colors.white)
                      : Text(
                          '$step',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.textMuted,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                if (summary != null)
                  Flexible(
                    child: Text(
                      summary!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}
