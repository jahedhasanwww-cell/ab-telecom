import 'package:flutter/material.dart';
import '../core/app_state.dart';

class NoticePopupDialog extends StatefulWidget {
  final List<dynamic> notices;
  const NoticePopupDialog({super.key, required this.notices});

  @override
  State<NoticePopupDialog> createState() => _NoticePopupDialogState();
}

class _NoticePopupDialogState extends State<NoticePopupDialog> {
  int _idx = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.notices.isEmpty) return const SizedBox.shrink();
    final item = widget.notices[_idx];
    final title = item['title']?.toString() ?? 'Welcome to AB Telecom';
    final body = item['body']?.toString() ?? '';
    final created = item['created_at']?.toString().split('T').first ?? '';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 32),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 18),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(70), blurRadius: 24, offset: const Offset(0, 10))],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [AppColors.primaryBlue, AppColors.emerald]),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.notifications_active, color: Colors.white, size: 22),
                      const SizedBox(width: 8),
                      Text('Notice (${_idx + 1}/${widget.notices.length})', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: AppColors.primaryBlue.withAlpha(24), shape: BoxShape.circle),
                            child: const Icon(Icons.campaign_rounded, color: AppColors.primaryBlue, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                                if (created.isNotEmpty) Text(created, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 310),
                        child: Row(
                          children: [
                            if (widget.notices.length > 1)
                              IconButton(
                                icon: const Icon(Icons.chevron_left_rounded, size: 30, color: AppColors.primaryBlue),
                                onPressed: () => setState(() => _idx = (_idx - 1 + widget.notices.length) % widget.notices.length),
                              ),
                            Expanded(child: SingleChildScrollView(child: Text(body, style: const TextStyle(fontSize: 14.5, height: 1.55)))),
                            if (widget.notices.length > 1)
                              IconButton(
                                icon: const Icon(Icons.chevron_right_rounded, size: 30, color: AppColors.primaryBlue),
                                onPressed: () => setState(() => _idx = (_idx + 1) % widget.notices.length),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 4,
            right: -6,
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE53935),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: [BoxShadow(color: Colors.black.withAlpha(60), blurRadius: 8)],
                ),
                child: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
