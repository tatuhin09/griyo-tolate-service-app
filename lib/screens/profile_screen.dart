import 'package:flutter/material.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4, // 4টি ট্যাব (My Post, Locked, Saved, Friends/Reviews)
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: Icon(Icons.notifications_none, color: Colors.redAccent, size: 30),
          actions: [
            Icon(Icons.reply, color: Colors.black, size: 28),
            SizedBox(width: 15),
            Icon(Icons.menu, color: Colors.black, size: 30),
            SizedBox(width: 15),
          ],
        ),
        body: Column(
          children: [
            // প্রোফাইল ইনফো সেকশন
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        children: [
                          Icon(Icons.person_add_alt, size: 28),
                          SizedBox(height: 4),
                          Text("এডিট প্রোফাইল", style: TextStyle(fontSize: 12)),
                        ],
                      ),
                      CircleAvatar(
                        radius: 45,
                        backgroundColor: Color(0xFF1E3A8A),
                        child: CircleAvatar(
                          radius: 42,
                          backgroundImage: NetworkImage('https://cdn-icons-png.flaticon.com/512/3135/3135715.png'), // ডেমো ছবি
                        ),
                      ),
                      Column(
                        children: [
                          Icon(Icons.bookmark_border, size: 28),
                          SizedBox(height: 4),
                          Text("সেভ প্রোফাইল", style: TextStyle(fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text(
                    "মো: তুহিন",
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A)),
                  ),
                  SizedBox(height: 5),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified, color: Colors.green, size: 16),
                        SizedBox(width: 5),
                        Text("ভেরিফাইড ইউজার", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  SizedBox(height: 15),
                  Text(
                    "Looking for the best modern houses? \nWelcome to TSearch!",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[700], fontSize: 14),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            
            // TabBar সেকশন (ছবির মতো)
            TabBar(
              labelColor: Colors.black,
              unselectedLabelColor: Colors.grey,
              indicatorColor: Colors.black,
              tabs: [
                Tab(icon: Icon(Icons.grid_on), text: 'পোস্ট'),
                Tab(icon: Icon(Icons.lock_outline), text: 'ভাড়া'),
                Tab(icon: Icon(Icons.bookmark_border), text: 'সেভড'),
                Tab(icon: Icon(Icons.people_outline), text: 'রিভিউ'),
              ],
            ),
            
            // Grid View সেকশন (ছবি বা বাসার লিস্ট দেখানোর জন্য)
            Expanded(
              child: TabBarView(
                children: [
                  _buildPhotoGrid(), // My Posts
                  _buildPhotoGrid(), // Locked/Rented
                  _buildPhotoGrid(), // Saved
                  Center(child: Text("কোনো রিভিউ নেই")), // Friends/Reviews
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // গ্রিড ভিউ ডিজাইন ফাংশন
  Widget _buildPhotoGrid() {
    return GridView.builder(
      padding: EdgeInsets.all(2),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3, // ৩ কলামের গ্রিড
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: 9, // ডেমো ৯টি পোস্ট
      itemBuilder: (context, index) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.grey[300],
            image: DecorationImage(
              image: NetworkImage('https://images.unsplash.com/photo-1560518883-ce09059eeffa?ixlib=rb-4.0.3&auto=format&fit=crop&w=500&q=60'), // ডেমো বাসার ছবি
              fit: BoxFit.cover,
            ),
          ),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(4.0),
              child: Row(
                children: [
                  Icon(Icons.play_arrow_outlined, color: Colors.white, size: 16),
                  Text(" 10${index}K", style: TextStyle(color: Colors.white, fontSize: 12)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}