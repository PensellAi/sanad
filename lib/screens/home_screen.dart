import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import '../models/wird_plan.dart';

class HomeScreen extends StatelessWidget {
  final WirdPlan plan;
  final FourLineWird wird;
  final bool loading;
  final int chunkNumber;
  final int totalChunks;
  final Future<void> Function() onMarkMemorized;
  final VoidCallback onOpenRecitation;

  const HomeScreen({
    super.key,
    required this.plan,
    required this.wird,
    required this.onMarkMemorized,
    required this.onOpenRecitation,
    this.loading = false,
    this.chunkNumber = 1,
    this.totalChunks = 1,
  });

  Future<void> _pinWidget(BuildContext context) async {
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported();
      if (supported == true) {
        await HomeWidget.requestPinWidget(
          qualifiedAndroidName: 'com.sanad.app.sanad.SanadWidgetProvider',
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('اختر إضافة لتثبيت ودجت سند على الشاشة الرئيسية')),
          );
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('اضغط ضغطة طويلة على الشاشة الرئيسية ← التطبيقات المصغّرة (Widgets) ← سند'),
            ),
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لإضافة الودجت: ضغطة طويلة على الشاشة الرئيسية ← Widgets ← سند'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = wird.plainLines;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(color: Color(0xFF1B5E4A), backgroundColor: Color(0xFFE8F2EE)),
          ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFCF7),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFC5A059), width: 1.4),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1B5E4A).withValues(alpha: 0.10),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${wird.surahTitle} · ص ${wird.pageNumber} ($chunkNumber/$totalChunks)',
                      style: const TextStyle(
                        color: Color(0xFF1B5E4A),
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.cloud_done_outlined, size: 18, color: Color(0xFF1B5E4A)),
                      const SizedBox(width: 4),
                      Text(
                        plan.cloudSyncEnabled ? 'متزامن' : 'محلي',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF5F7069)),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(color: Color(0x33C5A059), height: 22),
              for (final line in lines)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0x22C5A059), width: 0.8),
                    ),
                  ),
                  child: Text(
                    line,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1F2D27),
                      height: 1.7,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E4A),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: onMarkMemorized,
                      icon: const Icon(Icons.check),
                      label: const Text('حفظتها (التالي)', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1B5E4A),
                      side: const BorderSide(color: Color(0xFF1B5E4A)),
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                    ),
                    onPressed: onOpenRecitation,
                    icon: const Icon(Icons.mic),
                    label: const Text('سمّع'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.tonalIcon(
          onPressed: () => _pinWidget(context),
          icon: const Icon(Icons.add_to_home_screen),
          label: const Text('تثبيت الودجت على الشاشة الرئيسية'),
        ),
      ],
    );
  }
}
