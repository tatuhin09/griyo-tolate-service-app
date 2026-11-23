import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/localization/app_language.dart';
import '../services/griyo_managed_content.dart';

Future<void> openManagedLink(Object? value) async {
  final url = Uri.tryParse(value?.toString() ?? '');
  if (url != null &&
      url.scheme == 'https' &&
      url.host.isNotEmpty &&
      url.userInfo.isEmpty) {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }
}

class GriyoBanners extends StatefulWidget {
  const GriyoBanners({super.key});

  @override
  State<GriyoBanners> createState() => _GriyoBannersState();
}

class _GriyoBannersState extends State<GriyoBanners>
    with WidgetsBindingObserver {
  late var _rows = GriyoManagedContent.banners();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {
        _page = 0;
        _rows = GriyoManagedContent.banners();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _rows,
    builder: (context, snapshot) {
      final rows = (snapshot.data ?? []).where((row) {
        final end = DateTime.tryParse(row['ends_at']?.toString() ?? '');
        return end == null || end.isAfter(DateTime.now());
      }).toList();
      if (rows.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          SizedBox(
            height: 135,
            child: PageView(
              key: ObjectKey(_rows),
              onPageChanged: (page) => setState(() => _page = page),
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        GriyoManagedContent.bannerUrl(
                          row['object_path'] as String,
                        ),
                        fit: BoxFit.cover,
                        semanticLabel: row['title'] as String,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (rows.length > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var index = 0; index < rows.length; index++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: index == _page ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: index == _page
                          ? AppColors.primary
                          : AppColors.borderStrong,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class GriyoSupportLinks extends StatelessWidget {
  const GriyoSupportLinks({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: GriyoManagedContent.settings(),
    builder: (context, snapshot) {
      final row = snapshot.data;
      if (row == null) return const SizedBox.shrink();
      final phone = row['support_phone'] as String?;
      return Wrap(
        spacing: 8,
        children: [
          if (phone != null)
            TextButton(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
              child: Text(context.tr('Call support', 'সাপোর্টে কল করুন')),
            ),
          if (row['terms_url'] != null)
            TextButton(
              onPressed: () => openManagedLink(row['terms_url']),
              child: Text(context.tr('Terms', 'শর্তাবলি')),
            ),
          if (row['privacy_url'] != null)
            TextButton(
              onPressed: () => openManagedLink(row['privacy_url']),
              child: Text(context.tr('Privacy policy', 'গোপনীয়তা নীতি')),
            ),
        ],
      );
    },
  );
}

class GriyoAnnouncementScreen extends StatelessWidget {
  const GriyoAnnouncementScreen({super.key, required this.announcement});

  final ManagedRow announcement;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Griyo update', 'Griyo-এর খবর'))),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          announcement['title'] as String,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        SelectableText(announcement['body'] as String),
      ],
    ),
  );
}
