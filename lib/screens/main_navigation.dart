import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import '../theme/app_colors.dart';
import 'add_post_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0; // হোম পেজ ডিফল্ট

  final List<Widget> _pages = [
    const HomeScreen(),
    const Center(child: Text('সার্চ পেজ', style: TextStyle(fontSize: 22))),
    const Center(child: Text('অ্যাড পোস্ট পেজ', style: TextStyle(fontSize: 22))),
    const Center(child: Text('নোটিফিকেশন/মেসেজ', style: TextStyle(fontSize: 22))),
    ProfileScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  // সাধারণ ৪টা আইকনের জন্য (হোম, সার্চ, মেসেজ, প্রোফাইল)
  Widget _navIcon(IconData icon, int index) {
    final bool isSelected = _selectedIndex == index;
    return IconButton(
      onPressed: () => _onItemTapped(index),
      splashRadius: 22,
      icon: Icon(
        icon,
        size: 24,
        color: isSelected ? AppColors.primary : AppColors.navInactive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: _pages[_selectedIndex],

      // আগে এখানে FloatingActionButton + CircularNotchedRectangle ব্যবহার
      // হওয়ায় প্লাসটা বার থেকে উপরে উঠে বড় দেখাচ্ছিল।
      // এখন সব ৫টা আইকন একই Row-তে, একই লাইনে — কোনো নচ/ওভারল্যাপ নেই।
      bottomNavigationBar: Container(
        height: 58,
        decoration: BoxDecoration(
          color: AppColors.navBackground,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _navIcon(Icons.home_outlined, 0),
            _navIcon(Icons.search, 1),

            // মাঝের প্লাস বাটন — এখন ছোট (42x42), বারের ভেতরেই বসানো
            GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AddPostScreen()),
                );
              },
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ), // BoxDecoration
                child: const Icon(Icons.add, color: Colors.white, size: 22),
              ), // Container
            ), // GestureDetector

            _navIcon(Icons.mail_outline, 3),
            _navIcon(Icons.person_outline, 4),
          ],
        ),
      ),
    );
  }
}