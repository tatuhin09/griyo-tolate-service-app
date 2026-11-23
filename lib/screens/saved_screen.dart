import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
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
  late var _saved = SavedService.savedStream();

  void _reload() => setState(() => _saved = SavedService.savedStream());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('Saved homes', 'সেভ করা বাসা')),
            const SizedBox(height: 2),
            Text(
              context.tr(
                'Your shortlisted homes',
                'আপনার পছন্দের বাসার তালিকা',
              ),
              style: const TextStyle(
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
                tooltip: context.tr('Search properties', 'সম্পত্তি খুঁজুন'),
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
            return GriyoEmptyState(
              icon: Icons.cloud_off_rounded,
              title: context.tr(
                'Saved homes unavailable',
                'সেভ করা বাসা লোড হয়নি',
              ),
              subtitle: context.tr(
                'Check your connection and try again.',
                'ইন্টারনেট সংযোগ দেখে আবার চেষ্টা করুন।',
              ),
              actionLabel: context.tr('Retry', 'আবার চেষ্টা করুন'),
              onAction: _reload,
            );
          }

          final docs = snapshot.data ?? [];

          if (docs.isEmpty) {
            return GriyoEmptyState(
              icon: Icons.bookmark_add_outlined,
              title: context.tr(
                'Build your shortlist',
                'পছন্দের বাসা সেভ করুন',
              ),
              subtitle: context.tr(
                'Homes you save will appear here.',
                'যে বাসাগুলো সেভ করবেন, সেগুলো এখানে দেখা যাবে।',
              ),
              actionLabel: NativeSupabaseAuth.enabled
                  ? null
                  : context.tr('Explore properties', 'সম্পত্তি দেখুন'),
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

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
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
            ),
          );
        },
      ),
    );
  }
}
