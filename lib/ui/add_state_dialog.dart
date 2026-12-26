import 'package:material_ui/material_ui.dart';

import 'custom_icons.dart';

/// The small form for a new Other-wheel state.
///
/// Title, an icon, and Save. Tapping the icon opens a grid of pictures.
class AddStateDialog extends StatefulWidget {
  const AddStateDialog({super.key});

  @override
  State<AddStateDialog> createState() => _AddStateDialogState();
}

class AddStateResult {
  const AddStateResult({required this.title, required this.icon});

  final String title;
  final int icon;
}

class _AddStateDialogState extends State<AddStateDialog> {
  final _title = TextEditingController();
  var _icon = customStateIcons.first.codePoint;
  var _picking = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give the state a title.');
      return;
    }
    Navigator.of(context).pop(AddStateResult(title: title, icon: _icon));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0B2422),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xFF2DD4BF)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: _picking ? _iconGrid() : _form(),
      ),
    );
  }

  Widget _form() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'New state',
          style: TextStyle(color: Color(0xFFCCFBF1), fontSize: 16),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          style: const TextStyle(color: Color(0xFFCCFBF1)),
          decoration: const InputDecoration(
            hintText: 'Title',
            hintStyle: TextStyle(color: Color(0xFF5EEAD4)),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF0F766E)),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF2DD4BF)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            key: const ValueKey('icon-selector'),
            onTap: () => setState(() => _picking = true),
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF2DD4BF)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(iconFromCode(_icon), color: const Color(0xFFCCFBF1)),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Color(0xFFFBBF24))),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const ValueKey('save-state'),
            onPressed: _save,
            child: const Text(
              'Save',
              style: TextStyle(color: Color(0xFFFBBF24)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _iconGrid() {
    return SizedBox(
      width: 280,
      height: 320,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Icon',
                  style: TextStyle(color: Color(0xFFCCFBF1), fontSize: 16),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _picking = false),
                icon: const Icon(Icons.close, color: Color(0xFF5EEAD4)),
              ),
            ],
          ),
          Expanded(
            child: GridView.builder(
              itemCount: customStateIcons.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 6,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemBuilder: (context, index) {
                final icon = customStateIcons[index];
                final selected = icon.codePoint == _icon;
                return InkWell(
                  key: ValueKey('pick-icon-${icon.codePoint}'),
                  onTap: () {
                    setState(() {
                      _icon = icon.codePoint;
                      _picking = false;
                    });
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFF0F766E)
                          : const Color(0xFF041614),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFF134E4A),
                      ),
                    ),
                    child: Icon(icon, color: const Color(0xFFCCFBF1), size: 22),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
