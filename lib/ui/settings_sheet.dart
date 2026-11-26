import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../data/settings_store.dart';
import 'theme.dart';

/// Server URL, API key, notification switch, battery exemption.
///
/// The API key is Mind Extension's `ACTIVITY_API_KEY`. It is written to
/// encrypted storage when you tap Save. It is not kept in the app's source.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late final TextEditingController _url;
  late final TextEditingController _key;
  String? _testResult;
  bool _testing = false;
  bool _saving = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.controller.settings.baseUrl);
    _key = TextEditingController(text: widget.controller.settings.apiKey);
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottom),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Settings',
                style: TextStyle(fontSize: 18, color: ChronoColors.text),
              ),
              const SizedBox(height: 16),
              _Field(
                label: 'Mind Extension URL',
                controller: _url,
                hint: 'https://your-app.vercel.app',
                helper: 'The site root. Do not add /api on the end.',
              ),
              const SizedBox(height: 12),
              _Field(
                label: 'API key',
                controller: _key,
                obscure: _obscure,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                helper: 'The ACTIVITY_API_KEY from the server.',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _TextButton(
                    label: _testing ? 'Testing' : 'Test connection',
                    onPressed: _testing ? null : _test,
                  ),
                  const SizedBox(width: 8),
                  _TextButton(
                    label: _saving ? 'Saving' : 'Save',
                    onPressed: _saving ? null : _save,
                  ),
                ],
              ),
              if (_testResult != null) ...[
                const SizedBox(height: 8),
                Text(
                  _testResult!,
                  style: const TextStyle(
                    color: ChronoColors.muted,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              _SwitchRow(
                title: 'Sticky notification',
                value: controller.notificationEnabled,
                onChanged: controller.setNotificationEnabled,
              ),
              _SwitchRow(
                title: 'Omnitrix bubble',
                value: controller.bubbleEnabled,
                onChanged: controller.setBubbleEnabled,
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'A purple watch that floats over other apps. Drag it to move it, tap it to turn the dial. Android will ask you to allow display over other apps.',
                  style: TextStyle(color: ChronoColors.muted, fontSize: 13),
                ),
              ),
              _TextButton(
                label: 'Preview the dial',
                onPressed: controller.openOmnitrixPreview,
              ),
              if (!controller.notificationsGranted)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Notifications are blocked for Chronotrix in Android settings.',
                    style: TextStyle(color: ChronoColors.muted, fontSize: 13),
                  ),
                ),
              _TextButton(
                label: controller.ignoringBatteryOptimizations
                    ? 'Battery optimization is off'
                    : 'Don\'t let Android stop Chronotrix',
                onPressed: controller.ignoringBatteryOptimizations
                    ? null
                    : controller.askToIgnoreBatteryOptimizations,
              ),
            ],
          );
        },
      ),
    );
  }

  AppSettings get _candidate {
    return AppSettings(
      baseUrl: AppSettings.normalizeBaseUrl(_url.text),
      apiKey: _key.text.trim(),
    );
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final message = await widget.controller.testConnection(_candidate);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = message;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.controller.saveSettings(baseUrl: _url.text, apiKey: _key.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _testResult = widget.controller.settings.isComplete
          ? 'Saved.'
          : 'Enter both the URL and the API key.';
    });
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.obscure = false,
    this.onToggleObscure,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final bool obscure;
  final VoidCallback? onToggleObscure;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: ChronoColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscure,
          autocorrect: false,
          style: const TextStyle(color: ChronoColors.text, fontSize: 15),
          cursorColor: ChronoColors.text,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: ChronoColors.border),
            isDense: true,
            filled: true,
            fillColor: ChronoColors.background,
            suffixIcon: onToggleObscure == null
                ? null
                : IconButton(
                    onPressed: onToggleObscure,
                    icon: Icon(
                      obscure ? Icons.visibility_off : Icons.visibility,
                      color: ChronoColors.muted,
                      size: 18,
                    ),
                  ),
            enabledBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: ChronoColors.border),
            ),
            focusedBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: ChronoColors.text),
            ),
          ),
        ),
        if (helper != null) ...[
          const SizedBox(height: 4),
          Text(
            helper!,
            style: const TextStyle(color: ChronoColors.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _TextButton extends StatelessWidget {
  const _TextButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: ChronoColors.text,
        side: const BorderSide(color: ChronoColors.border),
        shape: const RoundedRectangleBorder(),
        visualDensity: VisualDensity.compact,
      ),
      child: Text(label),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: const TextStyle(color: ChronoColors.text)),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: ChronoColors.text,
          activeTrackColor: ChronoColors.raised,
        ),
      ],
    );
  }
}

void showSettingsSheet(BuildContext context, AppController controller) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: ChronoColors.card,
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: ChronoColors.border),
    ),
    builder: (context) => SettingsSheet(controller: controller),
  );
}
