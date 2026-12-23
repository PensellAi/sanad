import 'package:flutter/material.dart';

/// تظهر بدل الورد عند تعذّر التحميل، حتى لا نعرض سورة غير التي اختارها المستخدم.
class LoadErrorView extends StatelessWidget {
  final bool loading;
  final VoidCallback onRetry;
  const LoadErrorView({super.key, required this.loading, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: Color(0xFF1B5E4A)));
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Color(0xFF9C7B37)),
            const SizedBox(height: 12),
            const Text(
              'تعذّر تحميل وردك. تأكد من الإنترنت وحاول مرة أخرى — مكانك في الحفظ محفوظ كما هو.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1B5E4A)),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
          ],
        ),
      ),
    );
  }
}
