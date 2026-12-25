import 'package:flutter/material.dart';
import '../services/update_service.dart';

/// «هناك تحديث جديد» أول الصفحة الرئيسية.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final service = UpdateService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([service.available, service.progress]),
      builder: (context, _) {
        if (!service.available.value) return const SizedBox.shrink();
        final progress = service.progress.value;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E4A),
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xFF1B5E4A),
              disabledForegroundColor: Colors.white,
              padding: const EdgeInsets.all(14),
            ),
            onPressed: progress == null ? service.install : null,
            icon: const Icon(Icons.system_update),
            label: Text(
              progress == null ? 'هناك تحديث جديد — اضغط هنا' : 'جاري تنزيل التحديث… $progress٪',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          )),
        );
      },
    );
  }
}
