import 'package:flutter/material.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/property/property_record.dart';
import '../services/saved_service.dart';
import '../theme/app_colors.dart';
import '../widgets/griyo_ui.dart';
import '../widgets/tolet_card.dart';
import 'details_screen.dart';
import 'search_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  late final _saved = SavedService.savedStream();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Saved homes'),
            SizedBox(height: 2),
            Text(
              'Your shortlist, ready when you are',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          if (!NativeSupabaseAuth.enabled)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: GriyoIconButton(
                icon: Icons.search_rounded,
                tooltip: 'Search properties',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
              ),
            ),
        ],
      ),
      body: StreamBuilder<List<PropertyRecord>>(
        stream: _saved,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const GriyoEmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Saved homes unavailable',
              subtitle: 'Check your connection and try again.',
            );
          }

          final docs = snapshot.data ?? [];

          if (docs.isEmpty) {
            return GriyoEmptyState(
              icon: Icons.bookmark_add_outlined,
              title: 'Build your shortlist',
              subtitle:
                  'Save properties you like and they will stay together here.',
              actionLabel: NativeSupabaseAuth.enabled
                  ? null
                  : 'Explore properties',
              onAction: NativeSupabaseAuth.enabled
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SearchScreen()),
                      );
                    },
            );
          }

          return ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 108),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final post = docs[index].toPost();

              return ToLetCard(
                post: post,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DetailsScreen(post: post),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
