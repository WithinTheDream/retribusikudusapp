import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../utils/database_helper.dart';
import '../profile/profile_page.dart';
import 'dashboard_petugas.dart';
import 'rekap_setoran_page.dart';
import 'rute_tps_page.dart';

class PetugasMainLayout extends StatefulWidget {
  const PetugasMainLayout({super.key});

  @override
  State<PetugasMainLayout> createState() => _PetugasMainLayoutState();
}

class _PetugasMainLayoutState extends State<PetugasMainLayout> {
  int _selectedIndex = 0;

  final List<Widget> _pages = const [
    DashboardPetugas(),
    RuteTpsPage(),
    RekapSetoranPage(),
    ProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _triggerAutoSync();
  }

  Future<void> _triggerAutoSync() async {
    final token = await AuthService.getToken();
    final userId = await AuthService.getUserId();
    if (token == null || userId == null) return;

    final summary = await DatabaseHelper().syncAllPending(
      token: token,
      userId: userId,
    );

    if (!mounted || summary.unauthorized) return;

    if (summary.synced > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✓ Berhasil menyinkronkan ${summary.synced} pembayaran offline ke server.',
          ),
          backgroundColor: const Color(0xFF059669),
          duration: const Duration(seconds: 3),
        ),
      );
    } else if (summary.requiresAttention > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '⚠ ${summary.requiresAttention} transaksi offline membutuhkan perhatian.',
          ),
          backgroundColor: const Color(0xFFD97706),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _onItemTapped(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
    });
    _triggerAutoSync();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: const Color(0xFF059669),
        unselectedItemColor: const Color(0xFF94A3B8),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.receipt_long_rounded),
            label: 'Tagihan',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping_rounded),
            label: 'Rute & Ambil',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Setoran',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
