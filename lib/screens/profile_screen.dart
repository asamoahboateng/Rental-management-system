import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:rental_system/modals/profile.dart';
import 'package:rental_system/screens/login_screen.dart';
import 'package:rental_system/theme/app_theme.dart';
import 'package:rental_system/utils/snackbar.dart';
import 'package:rental_system/widgets/ui.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with TickerProviderStateMixin {
  void _showAnimatedSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    AppToast.show(context, message, isError: isError);
  }

  Future<void> _updateProfile(String name, String? profileImageUrl) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showAnimatedSnackBar('Please sign in to update profile', isError: true);
      return;
    }

    try {
      final userProfile = UserProfile(
        uid: user.uid,
        name: name,
        email: user.email ?? '',
        profileImageUrl: profileImageUrl,
      );
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(userProfile.toMap());
      _showAnimatedSnackBar('Profile updated successfully');
      print('Profile updated for user ${user.uid}: ${userProfile.toMap()}');
    } catch (e) {
      _showAnimatedSnackBar('Error updating profile: $e', isError: true);
      print('Error updating profile for user ${user.uid}: $e');
    }
  }

  Future<void> _changePassword(
      String currentPassword, String newPassword) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showAnimatedSnackBar('Please sign in to change password', isError: true);
      return;
    }

    try {
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(newPassword);
      _showAnimatedSnackBar('Password changed successfully');
      print('Password changed for user ${user.uid}');
    } catch (e) {
      _showAnimatedSnackBar('Error changing password: $e', isError: true);
      print('Error changing password for user ${user.uid}: $e');
    }
  }

  Future<Map<String, dynamic>> _fetchBusinessStats() async {
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final now = DateTime.now();
      final startOfMonth = DateTime(now.year, now.month, 1);
      final endOfMonth = DateTime(now.year, now.month + 1, 0);

      final rentalsSnapshot = await FirebaseFirestore.instance
          .collection('rentals')
          .where('userId', isEqualTo: user.uid)
          .where('status', isEqualTo: 'completed')
          .where('endDate',
              isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth))
          .where('endDate', isLessThanOrEqualTo: Timestamp.fromDate(endOfMonth))
          .get();

      double totalRevenue = 0;
      for (var doc in rentalsSnapshot.docs) {
        final rental = doc.data();
        totalRevenue +=
            double.tryParse(rental['totalAmount']?.toString() ?? '0.0') ?? 0.0;
      }

      final activeRentalsSnapshot = await FirebaseFirestore.instance
          .collection('rentals')
          .where('userId', isEqualTo: user.uid)
          .where('status', whereIn: ['active', 'upcoming']).get();
      final activeRentalsCount = activeRentalsSnapshot.docs.length;

      final clientsSnapshot = await FirebaseFirestore.instance
          .collection('clients')
          .where('userId', isEqualTo: user.uid)
          .get();
      final totalClients = clientsSnapshot.docs.length;

      final itemsSnapshot = await FirebaseFirestore.instance
          .collection('rental_items')
          .where('userId', isEqualTo: user.uid)
          .get();
      final inventoryItems = itemsSnapshot.docs.length;

      print(
          'Fetched business stats: revenue=$totalRevenue, activeRentals=$activeRentalsCount, clients=$totalClients, items=$inventoryItems');

      return {
        'totalRevenue': totalRevenue,
        'activeRentals': activeRentalsCount,
        'totalClients': totalClients,
        'inventoryItems': inventoryItems,
      };
    } catch (e) {
      print('Error fetching business stats: $e');
      return {
        'totalRevenue': 0.0,
        'activeRentals': 0,
        'totalClients': 0,
        'inventoryItems': 0,
      };
    }
  }

  void _showEditProfileDialog(UserProfile? userProfile) {
    final nameController = TextEditingController(text: userProfile?.name ?? '');
    final imageUrlController =
        TextEditingController(text: userProfile?.profileImageUrl ?? '');

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Edit Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: imageUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Profile Image URL (Optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                if (nameController.text.trim().isEmpty) {
                  _showAnimatedSnackBar('Name cannot be empty', isError: true);
                  return;
                }
                await _updateProfile(
                  nameController.text.trim(),
                  imageUrlController.text.trim().isEmpty
                      ? null
                      : imageUrlController.text.trim(),
                );
                Navigator.of(context).pop();
              },
              child: const Text('Save'),
            ),
          ],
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
          message: 'Sign in to view your profile.',
          action: FilledButton(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
            child: const Text('Sign in'),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (userSnapshot.hasError) {
              print('Error in userSnapshot: ${userSnapshot.error}');
              return const EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Couldn\'t load your profile',
                message: 'Check your connection and try again.',
              );
            }

            UserProfile userProfile;
            if (userSnapshot.hasData && userSnapshot.data!.exists) {
              try {
                userProfile = UserProfile.fromMap(
                    userSnapshot.data!.data()! as Map<String, dynamic>);
              } catch (e) {
                print(
                    'Error parsing user profile: $e, data: ${userSnapshot.data!.data()}');
                userProfile = UserProfile(
                  uid: user.uid,
                  name: user.displayName ?? 'User',
                  email: user.email ?? 'No email',
                );
              }
            } else {
              userProfile = UserProfile(
                uid: user.uid,
                name: user.displayName ?? 'User',
                email: user.email ?? 'No email',
              );
              // Create the user profile document if it is missing
              FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .set(userProfile.toMap())
                  .then((_) =>
                      print('Created default user profile for ${user.uid}'))
                  .catchError(
                      (e) => print('Error creating default user profile: $e'));
            }

            final displayName =
                userProfile.name.isNotEmpty ? userProfile.name : 'User';

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                const PageHeader(eyebrow: 'Account', title: 'Profile'),
                const SizedBox(height: 20),
                // Identity
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          InitialsAvatar(
                            name: displayName,
                            imageUrl: userProfile.profileImageUrl,
                            size: 64,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  userProfile.email.isNotEmpty
                                      ? userProfile.email
                                      : 'No email',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // Business stats
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SectionLabel(
                    'This month',
                    trailing: Text(
                      DateFormat('MMMM yyyy').format(DateTime.now()),
                      style: const TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                FutureBuilder<Map<String, dynamic>>(
                  future: _fetchBusinessStats(),
                  builder: (context, statsSnapshot) {
                    if (statsSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (statsSnapshot.hasError) {
                      print('Error in statsSnapshot: ${statsSnapshot.error}');
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Couldn\'t load stats'),
                      );
                    }
                    final stats = statsSnapshot.data ??
                        {
                          'totalRevenue': 0.0,
                          'activeRentals': 0,
                          'totalClients': 0,
                          'inventoryItems': 0,
                        };
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          _RevenueCard(
                            amount: (stats['totalRevenue'] as num).toDouble(),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: StatTile(
                                  data: StatData(
                                      'Active rentals',
                                      '${stats['activeRentals']}',
                                      Icons.receipt_long_outlined,
                                      Tone.success),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: StatTile(
                                  data: StatData(
                                      'Clients',
                                      '${stats['totalClients']}',
                                      Icons.people_outline,
                                      Tone.info),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: StatTile(
                                  data: StatData(
                                      'Items',
                                      '${stats['inventoryItems']}',
                                      Icons.inventory_2_outlined,
                                      Tone.accent),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
                // Settings
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: SectionLabel('Settings'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _SettingsItem(
                          icon: Icons.lock_outline_rounded,
                          title: 'Change password',
                          subtitle: 'Update your account password',
                          onTap: _showChangePasswordDialog,
                        ),
                        const Divider(indent: 64),
                        _SettingsItem(
                          icon: Icons.info_outline_rounded,
                          title: 'About',
                          subtitle: 'App version and information',
                          onTap: () => _showAboutDialog(context),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: OutlinedButton.icon(
                    onPressed: () => _showLogoutDialog(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      backgroundColor: AppColors.surface,
                    ),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Log out'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showChangePasswordDialog() {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Change Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentPasswordController,
                decoration: const InputDecoration(
                  labelText: 'Current Password',
                ),
                obscureText: true,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: newPasswordController,
                decoration: const InputDecoration(
                  labelText: 'New Password',
                ),
                obscureText: true,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: confirmPasswordController,
                decoration: const InputDecoration(
                  labelText: 'Confirm New Password',
                ),
                obscureText: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            FilledButton(
              child: const Text('Change'),
              onPressed: () async {
                if (newPasswordController.text !=
                    confirmPasswordController.text) {
                  _showAnimatedSnackBar('Passwords do not match',
                      isError: true);
                  return;
                }
                if (newPasswordController.text.length < 6) {
                  _showAnimatedSnackBar(
                      'New password must be at least 6 characters',
                      isError: true);
                  return;
                }
                await _changePassword(
                  currentPasswordController.text,
                  newPasswordController.text,
                );
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('About Rental Manager'),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Version: 1.0.0'),
              SizedBox(height: 8),
              Text(
                  'A comprehensive rental management system for managing inventory, clients, and rentals.'),
              SizedBox(height: 8),
              Text('© 2025 Rental Manager. All rights reserved.'),
            ],
          ),
          actions: [
            TextButton(
              child: const Text('Close'),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );
      },
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Logout'),
          content: const Text('Are you sure you want to logout?'),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            TextButton(
              style: dangerTextButton,
              child: const Text('Log out'),
              onPressed: () async {
                try {
                  await FirebaseAuth.instance.signOut();
                  print('User logged out');
                  Navigator.of(context).pop();
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                } catch (e) {
                  _showAnimatedSnackBar('Error logging out: $e', isError: true);
                  print('Error logging out: $e');
                }
              },
            ),
          ],
        );
      },
    );
  }
}

class _RevenueCard extends StatelessWidget {
  final double amount;
  const _RevenueCard({required this.amount});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -10,
            top: -10,
            child: Icon(
              Icons.payments_outlined,
              size: 96,
              color: Colors.white.withValues(alpha: 0.07),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Revenue from completed rentals',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Text(
                    'GHC ',
                    style: TextStyle(
                      color: AppColors.saffron,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    NumberFormat('#,##0.00').format(amount),
                    style: const TextStyle(
                      fontFamily: AppFonts.display,
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.inkTint,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Icon(icon, size: 20, color: AppColors.ink),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
      trailing: const Icon(Icons.chevron_right_rounded,
          color: AppColors.textFaint),
      onTap: onTap,
    );
  }
}
