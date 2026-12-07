import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';

class AdminInAppUpdateDialog extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const AdminInAppUpdateDialog({super.key, required this.api, required this.state});

  @override
  State<AdminInAppUpdateDialog> createState() => _AdminInAppUpdateDialogState();
}

class _AdminInAppUpdateDialogState extends State<AdminInAppUpdateDialog> {
  bool _checking = true;
  bool _downloading = false;
  bool _hasUpdate = false;
  bool _needsPerm = false;
  int _progress = 0;
  String _latestVer = kAdminVersion;
  String _apkUrl = '';
  String _notes = '';
  String _statusMsg = '';

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    NativeAdminUpdater.clearListener();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() { _checking = true; _statusMsg = ''; });
    String latestVer = kAdminVersion;
    String apkUrl = '';
    String notes = '';

    final gh = await widget.api.checkGithubRelease();
    if (gh != null) {
      final tag = (gh['tag_name']?.toString() ?? '').replaceAll(RegExp(r'^[vV]'), '').trim();
      if (tag.isNotEmpty) latestVer = tag;
      notes = gh['body']?.toString().trim() ?? '';
      if (gh['assets'] is List) {
        for (final a in gh['assets']) {
          final name = a['name']?.toString().toLowerCase() ?? '';
          final dl = a['browser_download_url']?.toString() ?? '';
          if (name.contains('admin') && name.endsWith('.apk') && dl.isNotEmpty) {
            apkUrl = dl;
            break;
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _checking = false;
        _latestVer = latestVer;
        _apkUrl = apkUrl;
        _notes = notes;
        _hasUpdate = apkUrl.isNotEmpty && isNewerVersion(latestVer, kAdminVersion);
      });
    }
  }

  Future<void> _startInAppInstall() async {
    if (_apkUrl.isEmpty) return;
    if (kIsWeb) {
      final u = Uri.tryParse(_apkUrl);
      if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
      return;
    }

    setState(() {
      _downloading = true;
      _needsPerm = false;
      _progress = 0;
      _statusMsg = 'অ্যাডমিন APK ডাউনলোড শুরু হচ্ছে...';
    });

    NativeAdminUpdater.listen((status, progress, msg) {
      if (!mounted) return;
      setState(() {
        _progress = progress;
        _statusMsg = msg;
        if (status == 'NEEDS_PERMISSION') {
          _downloading = false;
          _needsPerm = true;
        } else if (status == 'DONE' || status == 'ERROR') {
          _downloading = false;
        }
      });
    });

    try {
      await NativeAdminUpdater.downloadAndInstallApk(_apkUrl, 'ab_telecom_admin_v$_latestVer.apk');
    } catch (e) {
      if (mounted) setState(() { _downloading = false; _statusMsg = 'ত্রুটি: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: AdminColors.headerGradient, shape: BoxShape.circle, boxShadow: [BoxShadow(color: AdminColors.brightBlue.withAlpha(80), blurRadius: 16, offset: const Offset(0, 6))]),
              child: Icon(_hasUpdate ? Icons.system_update_rounded : Icons.verified_rounded, color: AdminColors.gold, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              _checking ? 'আপডেট চেক করা হচ্ছে...' : _hasUpdate ? 'নতুন অ্যাডমিন আপডেট প্রস্তুত! 🚀' : 'অ্যাডমিন অ্যাপ সর্বশেষ ভার্সনে আছে ✅',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: AdminColors.brightBlue.withAlpha(32), borderRadius: BorderRadius.circular(20)),
              child: Text(_hasUpdate ? 'v$kAdminVersion  →  v$_latestVer' : 'Current Version: v$kAdminVersion', style: const TextStyle(fontWeight: FontWeight.w800, color: AdminColors.gold, fontSize: 13)),
            ),
            if (_checking) ...[
              const SizedBox(height: 20),
              const CircularProgressIndicator(),
              const SizedBox(height: 10),
            ] else ...[
              const SizedBox(height: 12),
              if (_hasUpdate && _notes.isNotEmpty) Text(_notes, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade400)),
              if (!_hasUpdate) Text('GitHub-এ নতুন আপডেট পুশ হলে এখানে ক্লিক করলেই সরাসরি অ্যাপের ভেতরে APK ডাউনলোড ও ইনস্টল হবে (কোনো ZIP নয়)।', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade400, height: 1.4)),
              if (_downloading || _statusMsg.isNotEmpty) ...[
                const SizedBox(height: 16),
                if (_downloading)
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: _progress > 0 ? _progress / 100.0 : null, minHeight: 10, backgroundColor: AdminColors.brightBlue.withAlpha(35), color: AdminColors.emerald)),
                const SizedBox(height: 8),
                Text(_statusMsg, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _needsPerm ? Colors.orange : AdminColors.emerald)),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), onPressed: _downloading ? null : () => Navigator.pop(context), child: const Text('Close'))),
                  if (_hasUpdate) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        icon: Icon(_needsPerm ? Icons.install_mobile_rounded : Icons.download_rounded, size: 18),
                        onPressed: _downloading ? null : _startInAppInstall,
                        label: Text(_needsPerm ? 'Install Now' : 'Update Now', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
