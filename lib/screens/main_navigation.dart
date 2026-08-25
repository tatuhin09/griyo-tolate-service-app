import 'package:flutter/material.dart';

import '../features/home/presentation/pages/home_screen.dart';
import '../features/home/presentation/widgets/home_bottom_nav_bar.dart';
import 'add_post_screen.dart';
import 'profile_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return const HomeScreen();
      case 1:
        return const Center(child: Text('Services page', style: TextStyle(fontSize: 22)));
      case 3:
        return const Center(child: Text('Saved page', style: TextStyle(fontSize: 22)));
      case 4:
        return const ProfileScreen();
      default:
        return const HomeScreen();
    }
  }

  Future<void> _openAddPost() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AddPostScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildBody(),
      bottomNavigationBar: HomeBottomNavBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        onCreateTap: _openAddPost,
      ),
    );
  }
}
