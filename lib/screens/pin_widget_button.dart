import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

/// زرار تثبيت الودجت: في صفحة الورد والإعدادات.
class PinWidgetButton extends StatelessWidget {
  const PinWidgetButton({super.key});

  Future<void> _pinWidget(BuildContext context) async {
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported();
      if (supported == true) {
        await HomeWidget.requestPinWidget(
          qualifiedAndroidName: 'com.sanad.app.sanad.SanadWidgetProvider',
        );
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اضغط ضغطة طويلة على الشاشة الرئيسية ← Widgets ← سند')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لإضافة الودجت: ضغطة طويلة على الشاشة الرئيسية ← Widgets ← سند')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
        onPressed: () => _pinWidget(context),
        icon: const Icon(Icons.add_to_home_screen),
        label: const Text('تثبيت الودجت على الشاشة الرئيسية'),
      );
}
