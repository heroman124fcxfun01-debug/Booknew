import 'package:flutter/material.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_components.dart';

const _languages = <String, String>{
  'vi': 'Tiếng Việt',
  'en': 'Tiếng Anh',
  'zh': 'Tiếng Trung',
  'ja': 'Tiếng Nhật',
  'ko': 'Tiếng Hàn',
  'fr': 'Tiếng Pháp',
  'de': 'Tiếng Đức',
  'ru': 'Tiếng Nga',
  'es': 'Tiếng Tây Ban Nha',
  'th': 'Tiếng Thái',
};

/// Tải sẵn hoặc xóa gói dịch ngoại tuyến (khoảng 30 MB mỗi ngôn ngữ).
Future<void> showTranslationPacksDialog(BuildContext context) {
  return showNeoFloatingDialog<void>(
    context: context,
    builder: (_) => const _TranslationPacks(),
  );
}

class _TranslationPacks extends StatefulWidget {
  const _TranslationPacks();

  @override
  State<_TranslationPacks> createState() => _TranslationPacksState();
}

class _TranslationPacksState extends State<_TranslationPacks> {
  final _models = OnDeviceTranslatorModelManager();
  final Set<String> _ready = {};
  final Set<String> _busy = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    for (final code in _languages.keys) {
      try {
        if (await _models.isModelDownloaded(code)) _ready.add(code);
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggle(String code) async {
    setState(() {
      _busy.add(code);
      _error = null;
    });
    try {
      final downloaded = _ready.contains(code);
      final ok = downloaded
          ? await _models.deleteModel(code)
          : await _models.downloadModel(code, isWifiRequired: false);
      if (!ok) throw StateError('thất bại');
      downloaded ? _ready.remove(code) : _ready.add(code);
    } catch (_) {
      _error = 'Không thực hiện được. Hãy kiểm tra mạng rồi thử lại.';
    }
    if (mounted) setState(() => _busy.remove(code));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Gói dịch ngoại tuyến',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(
            'Tải một lần, sau đó dịch không cần mạng. Muốn dịch sang tiếng Việt '
            'cần gói của cả hai ngôn ngữ (tiếng Anh có sẵn).',
            style: TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.45),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final e in _languages.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(e.value,
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                        if (_busy.contains(e.key))
                          const Padding(
                            padding: EdgeInsets.all(10),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else if (e.key == 'en')
                          const Padding(
                            padding: EdgeInsets.all(10),
                            child: Text('Có sẵn',
                                style: TextStyle(fontSize: 11.5)),
                          )
                        else
                          TextButton(
                            onPressed: () => _toggle(e.key),
                            child: Text(
                              _ready.contains(e.key) ? 'Xóa' : 'Tải về',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _ready.contains(e.key)
                                    ? BooknewColors.coralRed
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Text(_error!,
                style: const TextStyle(
                    fontSize: 11.5, color: BooknewColors.coralRed)),
          const SizedBox(height: 8),
          NeoPrimaryButton(
              text: 'Đóng', onTap: () => Navigator.of(context).pop()),
        ],
      ),
    );
  }
}
