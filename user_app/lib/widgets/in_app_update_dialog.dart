import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';

class InAppUpdateDialog extends StatefulWidget {
  final ApiService api;
  final AppState state;
  const InAppUpdateDialog({super.key, required this.api, required this.state});

  @override
  State<InAppUpdateDialog> createState() => _InAppUpdateDialogState();
}

class _InAppUpdateDialogState extends State<InAppUpdateDialog> {
  bool _checking = true;
  bool _downloading = false;
  bool _hasUpdate = false;
  bool _needsPerm = false;
  int _progress = 0;
  String _latestVer = kAppVersion;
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
    NativeUpdater.clearListener();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() { _checking = true; _statusMsg = ''; });
    String latestVer = kAppVersion;
    String apkUrl = '';
    String notes = '';

    // 1. Auto-fetch directly from GitHub Releases (raw .apk asset, NEVER .zip!)
    final gh = await widget.api.checkGithubRelease();
    if (gh != null) {
      final tag = (gh['tag_name']?.toString() ?? '').replaceAll(RegExp(r'^[vV]'), '').trim();
      if (tag.isNotEmpty) latestVer = tag;
      notes = gh['body']?.toString().trim() ?? '';
      if (gh['assets'] is List) {
        for (final a in gh['assets']) {
          final name = a['name']?.toString().toLowerCase() ?? '';
          final dl = a['browser_download_url']?.toString() ?? '';
          if (name.contains('user') && name.endsWith('.apk') && dl.isNotEmpty) {
            apkUrl = dl;
            break;
          }
        }
        if (apkUrl.isEmpty) {
          for (final a in gh['assets']) {
            final name = a['name']?.toString().toLowerCase() ?? '';
            final dl = a['browser_download_url']?.toString() ?? '';
            if (name.endsWith('.apk') && !name.contains('admin') && dl.isNotEmpty) {
              apkUrl = dl;
              break;
            }
          }
        }
      }
    }

    // 2. Fallback to Admin Settings direct .apk URL if explicitly configured
    if (apkUrl.isEmpty) {
      final upd = widget.state.appUpdate;
      final adminUrl = upd['userApkUrl']?.toString().trim() ?? '';
      if (adminUrl.toLowerCase().endsWith('.apk')) {
        apkUrl = adminUrl;
        final v = upd['latestVersion']?.toString().trim() ?? '';
        if (v.isNotEmpty) latestVer = v;
      }
    }

    if (mounted) {
      setState(() {
        _checking = false;
        _latestVer = latestVer;
        _apkUrl = apkUrl;
        _notes = notes;
        _hasUpdate = apkUrl.isNotEmpty && isNewerVersion(latestVer, kAppVersion);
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
      _statusMsg = widget.state.t('আপডেট ডাউনলোড শুরু হচ্ছে...', 'Starting direct APK download...');
    });

    NativeUpdater.listen((status, progress, msg) {
      if (!mounted) return;
      setState(() {
        _progress = progress;
        _statusMsg = msg;
        if (status == 'NEEDS_PERMISSION') {
          _downloading = false;
          _needsPerm = true;
        } else if (status == 'DONE') {
          _downloading = false;
        } else if (status == 'ERROR') {
          _downloading = false;
        }
      });
    });

    try {
      await NativeUpdater.downloadAndInstallApk(_apkUrl, 'ab_telecom_user_v$_latestVer.apk');
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _statusMsg = 'ত্রুটি: $e';
        });
      }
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
              decoration: BoxDecoration(
                gradient: AppColors.headerGradient,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: AppColors.primaryBlue.withAlpha(70), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: Icon(_hasUpdate ? Icons.system_update_rounded : Icons.verified_rounded, color: Colors.white, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              _checking
                  ? widget.state.t('আপডেট চেক করা হচ্ছে...', 'Checking for Update...')
                  : _hasUpdate
                      ? widget.state.t('নতুন আপডেট প্রস্তুত! 🚀', 'New Update Ready! 🚀')
                      : widget.state.t('আপনি সর্বশেষ ভার্সনে আছেন ✅', 'You Are Up to Date ✅'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: AppColors.primaryBlue.withAlpha(22), borderRadius: BorderRadius.circular(20)),
              child: Text(
                _hasUpdate ? 'v$kAppVersion  →  v$_latestVer' : 'Current Version: v$kAppVersion',
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryBlue, fontSize: 13),
              ),
            ),
            if (_checking) ...[
              const SizedBox(height: 20),
              const CircularProgressIndicator(),
              const SizedBox(height: 10),
            ] else ...[
              const SizedBox(height: 12),
              if (_hasUpdate && _notes.isNotEmpty)
                Text(_notes, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
              if (!_hasUpdate)
                Text(
                  widget.state.t('নতুন কোনো আপডেট এলে এখানে ক্লিক করলেই সরাসরি অ্যাপের ভেতরে ডাউনলোড ও ইনস্টল হবে।', 'When a new release is published, tap here to download and install directly inside the app.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600, height: 1.4),
                ),
              if (_downloading || _statusMsg.isNotEmpty) ...[
                const SizedBox(height: 16),
                if (_downloading)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: _progress > 0 ? _progress / 100.0 : null, minHeight: 10, backgroundColor: AppColors.primaryBlue.withAlpha(30), color: AppColors.emerald),
                  ),
                const SizedBox(height: 8),
                Text(_statusMsg, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _needsPerm ? Colors.orange : AppColors.emerald)),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      onPressed: _downloading ? null : () => Navigator.pop(context),
                      child: Text(widget.state.t('বন্ধ করুন', 'Close')),
                    ),
                  ),
                  if (_hasUpdate) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        icon: Icon(_needsPerm ? Icons.install_mobile_rounded : Icons.download_rounded, size: 18),
                        onPressed: _downloading ? null : _startInAppInstall,
                        label: Text(_needsPerm ? widget.state.t('আবার ইনস্টল', 'Install Now') : widget.state.t('আপডেট করুন', 'Update Now'), style: const TextStyle(fontWeight: FontWeight.w800)),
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
