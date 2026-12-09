import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:rental_system/modals/clients.dart';
import 'package:rental_system/modals/rental.dart';
import 'package:rental_system/modals/rental_item.dart';
import 'package:intl/intl.dart';
import 'package:rental_system/screens/add_rentals.dart';
import 'package:rental_system/theme/app_theme.dart';
import 'package:rental_system/utils/snackbar.dart';
import 'package:rental_system/widgets/ui.dart';

class RentalsScreen extends StatefulWidget {
  const RentalsScreen({super.key});

  @override
  State<RentalsScreen> createState() => _RentalsScreenState();
}

class _RentalsScreenState extends State<RentalsScreen>
    with TickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<Rental> _filteredRentals = [];
  List<Rental> _allRentals = [];
  RentalStatus? _statusFilter;
  String _lastSearchQuery = '';
  RentalStatus? _lastStatusFilter;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _filteredRentals = [];
    _allRentals = [];
    _searchController.addListener(_onSearchChanged);
    _searchFocusNode.addListener(() {
      print('Search TextField focus changed: ${_searchFocusNode.hasFocus}');
    });
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim().toLowerCase();
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    // Only update if query or filter has changed
    if (query != _lastSearchQuery || _statusFilter != _lastStatusFilter) {
      _debounce = Timer(const Duration(milliseconds: 600), () {
        setState(() {
          _lastSearchQuery = query;
          _lastStatusFilter = _statusFilter;
          _filteredRentals = _allRentals.where((rental) {
            final matchesSearch = query.isEmpty ||
                rental.clientId.toLowerCase().contains(query) ||
                rental.itemId.toLowerCase().contains(query);
            final matchesStatus =
                _statusFilter == null || rental.status == _statusFilter;
            return matchesSearch && matchesStatus;
          }).toList();
        });
        print(
            'Search query: "$query", status filter: ${_statusFilter?.name ?? 'All'}, filtered rentals: ${_filteredRentals.length}');
      });
    }
  }

  void _showAnimatedSnackBar(SnackBar snackBar) {
    final content = snackBar.content;
    final message = content is Text ? (content.data ?? '') : '';
    final isError = snackBar.backgroundColor == Colors.red ||
        message.startsWith('Error') ||
        message.startsWith('Cannot') ||
        message.startsWith('Please');
    if (!mounted) return;
    AppToast.show(context, message, isError: isError);
  }

  Future<void> _markAsReturned(Rental rental) async {
    try {
      final batch = FirebaseFirestore.instance.batch();
      final rentalRef =
          FirebaseFirestore.instance.collection('rentals').doc(rental.id);
      final itemRef = FirebaseFirestore.instance
          .collection('rental_items')
          .doc(rental.itemId);

      // Update rental status to completed
      batch.update(rentalRef, {'status': RentalStatus.completed.name});

      // Increment availableQuantity in rental_items
      final itemDoc = await itemRef.get();
      if (itemDoc.exists) {
        final item = RentalItem.fromMap(itemDoc.data()!);
        batch.update(itemRef, {
          'availableQuantity': item.availableQuantity + rental.quantity,
        });
      } else {
        throw Exception('Item ${rental.itemId} not found');
      }

      await batch.commit();
      _showAnimatedSnackBar(
        const SnackBar(content: Text('Rental marked as returned')),
      );
      print(
          'Rental ${rental.id} marked as returned, updated item ${rental.itemId}');
    } catch (e) {
      _showAnimatedSnackBar(
        SnackBar(content: Text('Error marking rental as returned: $e')),
      );
      print('Error marking rental ${rental.id} as returned: $e');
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
          message: 'Sign in to view your rentals.',
          action: FilledButton(
            onPressed: () => Navigator.pushNamed(context, '/login'),
            child: const Text('Sign in'),
          ),
        ),
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const AddRentalScreen()),
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New rental'),
        tooltip: 'Add New Rental',
      ),
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('rentals')
              .where('userId', isEqualTo: user.uid)
              .snapshots(),
          builder: (context, snapshot) {
            final header = PageHeader(
              eyebrow: 'Rentals',
              title: 'Bookings',
              bottom: AppSearchField(
                key: const ValueKey('searchRentalTextField'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                hint: 'Search rentals',
                onClear: () {
                  _searchController.clear();
                  _searchFocusNode.requestFocus();
                  setState(() {
                    _filteredRentals = _allRentals;
                    _lastSearchQuery = '';
                  });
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
                    title: 'Couldn\'t load rentals',
                    message: 'Check your connection and try again.',
                  ),
                ),
              ]);
            }

            _allRentals = (snapshot.data?.docs ?? [])
                .map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  data['id'] = doc.id; // Ensure ID is included
                  try {
                    return Rental.fromMap(data);
                  } catch (e) {
                    print('Error parsing Firestore rental: $e, data: $data');
                    return null;
                  }
                })
                .where((rental) => rental != null)
                .cast<Rental>()
                .toList();

            // Update filtered rentals only if necessary
            if (_searchController.text.isEmpty && _statusFilter == null) {
              _filteredRentals = _allRentals;
            } else {
              _onSearchChanged();
            }

            int count(RentalStatus s) =>
                _allRentals.where((r) => r.status == s).length;

            return Column(
              children: [
                header,
                StatStrip(stats: [
                  StatData('Active', '${count(RentalStatus.active)}',
                      Icons.play_circle_outline, Tone.success),
                  StatData('Completed', '${count(RentalStatus.completed)}',
                      Icons.check_circle_outline, Tone.neutral),
                  StatData('Overdue', '${count(RentalStatus.overdue)}',
                      Icons.warning_amber_rounded, Tone.danger),
                ]),
                _buildStatusFilter(),
                Expanded(
                  child: _allRentals.isEmpty
                      ? EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'No rentals yet',
                          message:
                              'Book items out to a client to start tracking.',
                          action: FilledButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const AddRentalScreen()),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create a rental'),
                          ),
                        )
                      : _filteredRentals.isEmpty
                          ? const EmptyState(
                              icon: Icons.filter_alt_off_outlined,
                              title: 'Nothing here',
                              message:
                                  'No rentals match this filter or search.',
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 4, 20, 100),
                              itemCount: _filteredRentals.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final rental = _filteredRentals[index];
                                return FutureBuilder<Map<String, dynamic>>(
                                  future: _fetchRentalDetails(rental),
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState ==
                                        ConnectionState.waiting) {
                                      return const _RentalCardSkeleton();
                                    }
                                    if (snapshot.hasError ||
                                        !snapshot.hasData) {
                                      print(
                                          'Error fetching rental details: ${snapshot.error}');
                                      return const SizedBox.shrink();
                                    }
                                    final details = snapshot.data!;
                                    final clientName =
                                        details['clientName'] as String;
                                    final itemName =
                                        details['itemName'] as String;
                                    final clientPhone =
                                        details['clientPhone'] as String;
                                    return _RentalCard(
                                      rental: rental,
                                      clientName: clientName,
                                      itemName: itemName,
                                      clientPhone: clientPhone,
                                      onTap: () => _showRentalDetailsDialog(
                                          context,
                                          rental,
                                          clientName,
                                          itemName,
                                          clientPhone),
                                    );
                                  },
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

  Widget _buildStatusFilter() {
    const options = <(RentalStatus?, String)>[
      (null, 'All'),
      (RentalStatus.active, 'Active'),
      (RentalStatus.upcoming, 'Upcoming'),
      (RentalStatus.completed, 'Completed'),
      (RentalStatus.overdue, 'Overdue'),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (status, label) = options[i];
          final selected = _statusFilter == status;
          return ChoiceChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            labelStyle: TextStyle(
              color: selected ? Colors.white : AppColors.text,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) {
              setState(() {
                _statusFilter = status;
                _onSearchChanged();
              });
            },
          );
        },
      ),
    );
  }

  Future<Map<String, dynamic>> _fetchRentalDetails(Rental rental) async {
    try {
      final clientDoc = await FirebaseFirestore.instance
          .collection('clients')
          .doc(rental.clientId)
          .get();
      final itemDoc = await FirebaseFirestore.instance
          .collection('rental_items')
          .doc(rental.itemId)
          .get();
      final client =
          clientDoc.exists ? Client.fromMap(clientDoc.data()!) : null;
      final item = itemDoc.exists ? RentalItem.fromMap(itemDoc.data()!) : null;
      print(
          'Fetched details for rental ${rental.id}: client=${client?.name}, item=${item?.name}');
      return {
        'clientName': client?.name ?? 'Unknown Client',
        'clientPhone': client?.phone ?? 'Unknown Phone',
        'itemName': item?.name ?? 'Unknown Item',
      };
    } catch (e) {
      print('Error fetching rental details for ${rental.id}: $e');
      return {
        'clientName': 'Unknown Client',
        'clientPhone': 'Unknown Phone',
        'itemName': 'Unknown Item',
      };
    }
  }

  void _showRentalDetailsDialog(BuildContext context, Rental rental,
      String clientName, String itemName, String clientPhone) {
    final fmt = DateFormat('EEE, d MMM yyyy');
    final days = rental.endDate.difference(rental.startDate).inDays;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        itemName,
                        style: Theme.of(sheetContext).textTheme.headlineSmall,
                      ),
                    ),
                    _statusPill(rental.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${rental.quantity} unit${rental.quantity == 1 ? '' : 's'} · ${days < 1 ? 1 : days} day${days <= 1 ? '' : 's'}',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.inkTint,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Row(
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'GHC ${rental.totalAmount}',
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                DetailRow(
                  icon: Icons.person_outline_rounded,
                  label: 'Client',
                  value: clientName,
                ),
                const Divider(),
                DetailRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: clientPhone,
                ),
                const Divider(),
                DetailRow(
                  icon: Icons.event_outlined,
                  label: 'Starts',
                  value: fmt.format(rental.startDate),
                ),
                const Divider(),
                DetailRow(
                  icon: Icons.event_available_outlined,
                  label: 'Ends',
                  value: fmt.format(rental.endDate),
                ),
                const SizedBox(height: 20),
                if (rental.status != RentalStatus.completed &&
                    rental.status != RentalStatus.overdue)
                  ElevatedButton.icon(
                    icon: const Icon(Icons.assignment_return_outlined),
                    label: const Text('Mark as returned'),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _markAsReturned(rental);
                    },
                  )
                else
                  OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Close'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Tone _toneFor(RentalStatus status) {
  switch (status) {
    case RentalStatus.active:
      return Tone.success;
    case RentalStatus.upcoming:
      return Tone.info;
    case RentalStatus.completed:
      return Tone.neutral;
    case RentalStatus.overdue:
      return Tone.danger;
  }
}

Widget _statusPill(RentalStatus status) {
  final name = status.name;
  return StatusPill(
    label: name[0].toUpperCase() + name.substring(1),
    tone: _toneFor(status),
  );
}

class _RentalCard extends StatelessWidget {
  final Rental rental;
  final String clientName;
  final String itemName;
  final String clientPhone;
  final VoidCallback onTap;

  const _RentalCard({
    required this.rental,
    required this.clientName,
    required this.itemName,
    required this.clientPhone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tone = _toneFor(rental.status);
    final range =
        '${DateFormat('d MMM').format(rental.startDate)} – ${DateFormat('d MMM').format(rental.endDate)}';
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          // Date badge
          Container(
            width: 56,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: tone.bg,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              children: [
                Text(
                  DateFormat('MMM').format(rental.startDate).toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: tone.fg,
                  ),
                ),
                Text(
                  '${rental.startDate.day}',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: tone.fg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  clientName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$itemName  ×${rental.quantity}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  range,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _statusPill(rental.status),
              const SizedBox(height: 10),
              Text(
                'GHC ${rental.totalAmount}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RentalCardSkeleton extends StatelessWidget {
  const _RentalCardSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: AppColors.fill,
            borderRadius: BorderRadius.circular(6),
          ),
        );
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          bar(56, 56),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(140, 14),
                const SizedBox(height: 8),
                bar(100, 12),
                const SizedBox(height: 8),
                bar(80, 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
