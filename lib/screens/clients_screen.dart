import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:rental_system/modals/clients.dart';
import 'package:rental_system/modals/rental.dart';
import 'package:rental_system/modals/rental_item.dart';
import 'package:rental_system/theme/app_theme.dart';
import 'package:rental_system/utils/snackbar.dart';
import 'package:rental_system/widgets/ui.dart';

class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen>
    with TickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<Client> _filteredClients = [];
  List<Client> _allClients = [];
  String _lastSearchQuery = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _filteredClients = [];
    _allClients = [];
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
    if (query != _lastSearchQuery) {
      _debounce = Timer(const Duration(milliseconds: 600), () {
        setState(() {
          _lastSearchQuery = query;
          _filteredClients = _allClients
              .where((client) =>
                  client.name.toLowerCase().contains(query) ||
                  client.email.toLowerCase().contains(query) ||
                  client.phone.contains(query))
              .toList();
        });
        print(
            'Search query: "$query", filtered clients: ${_filteredClients.length}');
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

  Future<void> _addClient(
      String name, String email, String phone, String address) async {
    print('Adding client: $name');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      print('No user logged in');
      _showAnimatedSnackBar(
        SnackBar(
          content: const Text('Please sign in to add clients'),
          backgroundColor: Colors.red,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
      return;
    }

    final client = Client(
      id: FirebaseFirestore.instance.collection('clients').doc().id,
      name: name,
      email: email,
      phone: phone,
      address: address,
      totalRentals: 0,
      activeRentals: 0,
      joinDate: DateTime.now(),
      userId: user.uid,
    );

    try {
      await FirebaseFirestore.instance
          .collection('clients')
          .doc(client.id)
          .set(client.toMap());
      print('Client added to Firestore: ${client.name}');
      _showAnimatedSnackBar(
        SnackBar(
          content: Text('${client.name} added!'),
          backgroundColor: Colors.green,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
    } catch (e) {
      print('Error adding client to Firestore: $e');
      _showAnimatedSnackBar(
        SnackBar(
          content: Text('Error adding client: $e'),
          backgroundColor: Colors.red,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
    }
  }

  Future<void> _editClient(Client client) async {
    print('Editing client: ${client.name}');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      print('No user logged in');
      _showAnimatedSnackBar(
        SnackBar(
          content: const Text('Please sign in to edit clients'),
          backgroundColor: Colors.red,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('clients')
          .doc(client.id)
          .update(client.toMap());
      print('Client updated in Firestore: ${client.name}');
      _showAnimatedSnackBar(
        SnackBar(
          content: Text('${client.name} updated!'),
          backgroundColor: Colors.green,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
    } catch (e) {
      print('Error updating client in Firestore: $e');
      _showAnimatedSnackBar(
        SnackBar(
          content: Text('Error updating client: $e'),
          backgroundColor: Colors.red,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
    }
  }

  Future<void> _deleteClient(String clientId) async {
    print('Deleting client with ID: $clientId');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      print('No user logged in');
      _showAnimatedSnackBar(
        SnackBar(
          content: const Text('Please sign in to delete clients'),
          backgroundColor: Colors.red,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
      return;
    }

    try {
      // First check if client has active rentals
      final activeRentals = await _fetchActiveRentals(clientId);
      if (activeRentals.isNotEmpty) {
        _showAnimatedSnackBar(
          SnackBar(
            content: const Text('Cannot delete client with active rentals'),
            backgroundColor: Colors.red,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 2),
            elevation: 6.0,
          ),
        );
        return;
      }

      await FirebaseFirestore.instance
          .collection('clients')
          .doc(clientId)
          .delete();
      print('Client deleted from Firestore');
      _showAnimatedSnackBar(
        SnackBar(
          content: const Text('Client deleted successfully'),
          backgroundColor: Colors.green,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
    } catch (e) {
      print('Error deleting client from Firestore: $e');
      _showAnimatedSnackBar(
        SnackBar(
          content: Text('Error deleting client: $e'),
          backgroundColor: Colors.red,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
          elevation: 6.0,
        ),
      );
    }
  }

  Future<List<Map<String, dynamic>>> _fetchActiveRentals(
      String clientId) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('rentals')
          .where('clientId', isEqualTo: clientId)
          .where('status', whereIn: ['active', 'upcoming']).get();

      final rentals = <Map<String, dynamic>>[];
      for (var doc in snapshot.docs) {
        final rental = Rental.fromMap(doc.data()..['id'] = doc.id);
        final itemDoc = await FirebaseFirestore.instance
            .collection('rental_items')
            .doc(rental.itemId)
            .get();
        final itemName = itemDoc.exists
            ? RentalItem.fromMap(itemDoc.data()!).name
            : 'Unknown';
        rentals.add({
          'rental': rental,
          'itemName': itemName,
        });
      }
      print('Fetched ${rentals.length} active rentals for client $clientId');
      return rentals;
    } catch (e) {
      print('Error fetching active rentals for client $clientId: $e');
      return [];
    }
  }

  void _showActiveRentalsDialog(BuildContext context, Client client) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Active rentals',
                      style: Theme.of(sheetContext).textTheme.headlineSmall),
                  const SizedBox(height: 2),
                  Text(client.name,
                      style: const TextStyle(color: AppColors.textMuted)),
                  const SizedBox(height: 16),
                  Flexible(
                    child: FutureBuilder<List<Map<String, dynamic>>>(
                      future: _fetchActiveRentals(client.id),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (snapshot.hasError || !snapshot.hasData) {
                          print(
                              'Error fetching active rentals: ${snapshot.error}');
                          return const Text('Couldn\'t load active rentals');
                        }
                        final rentals = snapshot.data!;
                        if (rentals.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              'No active rentals right now.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          );
                        }
                        return ListView.separated(
                          shrinkWrap: true,
                          itemCount: rentals.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (context, index) {
                            final rentalData = rentals[index];
                            final rental = rentalData['rental'] as Rental;
                            final itemName = rentalData['itemName'] as String;
                            final fmt = DateFormat('d MMM');
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$itemName  ×${rental.quantity}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${fmt.format(rental.startDate)} – ${fmt.format(rental.endDate)}',
                                          style: const TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    'GHC ${rental.totalAmount}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'You are signed out',
          message: 'Sign in to view your clients.',
          action: FilledButton(
            onPressed: () => Navigator.pushNamed(context, '/login'),
            child: const Text('Sign in'),
          ),
        ),
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddClientDialog(context),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add client'),
        tooltip: 'Add New Client',
      ),
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('clients')
              .where('userId', isEqualTo: user.uid)
              .snapshots(),
          builder: (context, snapshot) {
            final header = PageHeader(
              eyebrow: 'Clients',
              title: 'People you rent to',
              bottom: AppSearchField(
                key: const ValueKey('searchClientTextField'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                hint: 'Search by name, email or phone',
                onClear: () {
                  _searchController.clear();
                  _searchFocusNode.requestFocus();
                  setState(() {
                    _filteredClients = _allClients;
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
                    title: 'Couldn\'t load clients',
                    message: 'Check your connection and try again.',
                  ),
                ),
              ]);
            }

            _allClients = (snapshot.data?.docs ?? [])
                .map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  data['id'] = doc.id;
                  try {
                    return Client.fromMap(data);
                  } catch (e) {
                    print('Error parsing Firestore client: $e, data: $data');
                    return null;
                  }
                })
                .where((client) => client != null)
                .cast<Client>()
                .toList();

            if (_searchController.text.isEmpty) {
              _filteredClients = _allClients;
            } else {
              _onSearchChanged();
            }

            final activeTotal =
                _allClients.fold(0, (sum, c) => sum + c.activeRentals);

            return Column(
              children: [
                header,
                StatStrip(stats: [
                  StatData('Clients', '${_allClients.length}',
                      Icons.people_outline, Tone.ink),
                  StatData('Active rentals', '$activeTotal',
                      Icons.receipt_long_outlined, Tone.success),
                ]),
                Expanded(
                  child: _allClients.isEmpty
                      ? EmptyState(
                          icon: Icons.people_outline_rounded,
                          title: 'No clients yet',
                          message:
                              'Add a client before you book their first rental.',
                          action: FilledButton.icon(
                            onPressed: () => _showAddClientDialog(context),
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                            label: const Text('Add a client'),
                          ),
                        )
                      : _filteredClients.isEmpty
                          ? const EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matches',
                              message: 'Try a different name or number.',
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 8, 20, 100),
                              itemCount: _filteredClients.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final client = _filteredClients[index];
                                return _ClientCard(
                                  client: client,
                                  onTap: () =>
                                      _showClientDetailsDialog(context, client),
                                  onActiveRentalsTap: () =>
                                      _showActiveRentalsDialog(context, client),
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

  List<Widget> _clientFields({
    required TextEditingController name,
    required TextEditingController email,
    required TextEditingController phone,
    required TextEditingController address,
  }) =>
      [
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Full name',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
        ),
        TextField(
          controller: email,
          decoration: const InputDecoration(
            labelText: 'Email',
            prefixIcon: Icon(Icons.alternate_email_rounded),
          ),
          keyboardType: TextInputType.emailAddress,
        ),
        TextField(
          controller: phone,
          decoration: const InputDecoration(
            labelText: 'Phone number',
            prefixIcon: Icon(Icons.phone_outlined),
          ),
          keyboardType: TextInputType.phone,
        ),
        TextField(
          controller: address,
          decoration: const InputDecoration(
            labelText: 'Address',
            prefixIcon: Icon(Icons.place_outlined),
          ),
          maxLines: 2,
          minLines: 1,
        ),
      ];

  void _showAddClientDialog(BuildContext context) {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final phoneController = TextEditingController();
    final addressController = TextEditingController();

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('New client'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: FieldStack(
                children: _clientFields(
                  name: nameController,
                  email: emailController,
                  phone: phoneController,
                  address: addressController,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            FilledButton(
              child: const Text('Add client'),
              onPressed: () async {
                if (nameController.text.trim().isEmpty ||
                    emailController.text.trim().isEmpty ||
                    phoneController.text.trim().isEmpty ||
                    addressController.text.trim().isEmpty) {
                  _showAnimatedSnackBar(
                    const SnackBar(
                      content: Text('Please fill all fields'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                await _addClient(
                  nameController.text.trim(),
                  emailController.text.trim(),
                  phoneController.text.trim(),
                  addressController.text.trim(),
                );
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _showClientDetailsDialog(BuildContext context, Client client) {
    final nameController = TextEditingController(text: client.name);
    final emailController = TextEditingController(text: client.email);
    final phoneController = TextEditingController(text: client.phone);
    final addressController = TextEditingController(text: client.address);
    final pageContext = this.context;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      InitialsAvatar(name: client.name, size: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              client.name,
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .headlineSmall,
                            ),
                            Text(
                              'Client since ${DateFormat('d MMM yyyy').format(client.joinDate)}',
                              style:
                                  const TextStyle(color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          data: StatData('Total rentals',
                              '${client.totalRentals}', Icons.history, Tone.ink),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          data: StatData(
                              'Active',
                              '${client.activeRentals}',
                              Icons.receipt_long_outlined,
                              Tone.success),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const SectionLabel('Contact details'),
                  FieldStack(
                    children: _clientFields(
                      name: nameController,
                      email: emailController,
                      phone: phoneController,
                      address: addressController,
                    ),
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
                            Navigator.of(sheetContext).pop();
                            final confirm = await showDialog<bool>(
                              context: pageContext,
                              builder: (BuildContext c) => AlertDialog(
                                title: Text('Delete ${client.name}?'),
                                content: const Text(
                                    'Clients with active rentals can\'t be deleted.'),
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
                            if (confirm == true) {
                              await _deleteClient(client.id);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          child: const Text('Save'),
                          onPressed: () async {
                            if (nameController.text.trim().isEmpty ||
                                emailController.text.trim().isEmpty ||
                                phoneController.text.trim().isEmpty ||
                                addressController.text.trim().isEmpty) {
                              _showAnimatedSnackBar(
                                const SnackBar(
                                  content: Text('Please fill all fields'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }

                            final updatedClient = client.copyWith(
                              name: nameController.text.trim(),
                              email: emailController.text.trim(),
                              phone: phoneController.text.trim(),
                              address: addressController.text.trim(),
                            );

                            await _editClient(updatedClient);
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ClientCard extends StatelessWidget {
  final Client client;
  final VoidCallback onTap;
  final VoidCallback onActiveRentalsTap;

  const _ClientCard({
    required this.client,
    required this.onTap,
    required this.onActiveRentalsTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasActive = client.activeRentals > 0;
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Row(
        children: [
          InitialsAvatar(name: client.name),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  client.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  client.phone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  client.email,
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: hasActive ? onActiveRentalsTap : null,
                child: StatusPill(
                  label: '${client.activeRentals} active',
                  tone: hasActive ? Tone.success : Tone.neutral,
                  icon: hasActive ? Icons.chevron_right_rounded : null,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${client.totalRentals} total',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textFaint,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
