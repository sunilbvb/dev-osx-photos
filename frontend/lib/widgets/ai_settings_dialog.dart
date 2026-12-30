import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/api_client.dart';

class AiSettingsDialog extends StatefulWidget {
  final AiConfig initial;
  final PhotosApiClient apiClient;
  final ValueChanged<AiConfig> onSave;

  const AiSettingsDialog({
    required this.initial,
    required this.apiClient,
    required this.onSave,
    super.key,
  });

  @override
  State<AiSettingsDialog> createState() => _AiSettingsDialogState();
}

class _AiSettingsDialogState extends State<AiSettingsDialog> {
  late String _provider;
  late TextEditingController _modelController;
  late TextEditingController _apiKeyController;
  late TextEditingController _ollamaUrlController;
  late bool _respectPiiGate;
  AiStatus? _status;
  bool _probing = true;

  @override
  void initState() {
    super.initState();
    _provider = widget.initial.provider;
    _modelController = TextEditingController(text: widget.initial.model);
    _apiKeyController = TextEditingController(text: widget.initial.apiKey);
    _ollamaUrlController = TextEditingController(text: widget.initial.ollamaUrl);
    _respectPiiGate = widget.initial.respectPiiGate;
    _probe();
  }

  @override
  void dispose() {
    _modelController.dispose();
    _apiKeyController.dispose();
    _ollamaUrlController.dispose();
    super.dispose();
  }

  Future<void> _probe() async {
    setState(() => _probing = true);
    try {
      final st = await widget.apiClient.getAiStatus(ollamaUrl: _ollamaUrlController.text.trim());
      if (!mounted) return;
      setState(() {
        _status = st;
        _probing = false;
      });
    } catch (_) {
      if (mounted) setState(() => _probing = false);
    }
  }

  void _save() {
    widget.onSave(
      AiConfig(
        provider: _provider,
        model: _modelController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        ollamaUrl: _ollamaUrlController.text.trim(),
        respectPiiGate: _respectPiiGate,
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 480, maxWidth: 640),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 14,
            children: [
              Text('Local & Frontier AI Settings', style: typography.display.sm.copyWith(fontWeight: .w600)),
              if (_probing)
                const FProgress()
              else if (_status != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FBadge(
                      variant: _status!.appleVisionAvailable ? .primary : .outline,
                      child: Text(
                        _status!.appleVisionAvailable ? 'Apple Vision OCR: Ready' : 'Apple Vision: Unavailable',
                      ),
                    ),
                    FBadge(
                      variant: _status!.lmstudioRunning ? .primary : .secondary,
                      child: Text(
                        _status!.lmstudioRunning
                            ? 'LM Studio: Running (${_status!.lmstudioModels.length} model(s))'
                            : 'LM Studio: Offline',
                      ),
                    ),
                    FBadge(
                      variant: _status!.ollamaRunning ? .primary : .secondary,
                      child: Text(
                        _status!.ollamaRunning
                            ? 'Ollama: Running (${_status!.ollamaModels.length} model(s))'
                            : 'Ollama: Offline',
                      ),
                    ),
                    FBadge(
                      variant: _status!.mlxVlmAvailable ? .primary : .outline,
                      child: Text(
                        _status!.mlxVlmAvailable
                            ? 'MLX-VLM: Ready'
                            : 'MLX-VLM: Optional',
                      ),
                    ),
                    FBadge(
                      variant: _status!.avconvertAvailable ? .secondary : .outline,
                      child: Text(
                        _status!.avconvertAvailable ? 'HEVC Video Shrink: Ready' : 'avconvert: Unavailable',
                      ),
                    ),
                  ],
                ),
              Text('Active AI Provider', style: typography.body.sm.copyWith(fontWeight: .w600)),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _providerChip('apple_vision', 'Apple Vision OCR (Offline)'),
                  _providerChip('lmstudio', 'LM Studio (Local VLM)'),
                  _providerChip('ollama', 'Ollama (Local VLM)'),
                  _providerChip('mlx_vlm', 'MLX-VLM (Apple Silicon)'),
                  _providerChip('gemini', 'Gemini (Opt-In)'),
                  _providerChip('openai', 'OpenAI (Opt-In)'),
                ],
              ),
              if (_provider == 'lmstudio' && _status != null && _status!.lmstudioModels.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in _status!.lmstudioModels.take(8))
                      FButton(
                        variant: _modelController.text == m ? .primary : .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => setState(() => _modelController.text = m),
                        child: Text(m),
                      ),
                  ],
                ),
              if (_provider == 'ollama') ...[
                FTextField(
                  control: .managed(controller: _ollamaUrlController),
                  label: const Text('Ollama URL'),
                  hint: 'http://127.0.0.1:11434',
                ),
                if (_status != null && _status!.ollamaModels.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final m in _status!.ollamaModels.take(6))
                        FButton(
                          variant: _modelController.text == m ? .primary : .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () => setState(() => _modelController.text = m),
                          child: Text(m),
                        ),
                    ],
                  ),
              ],
              if (_provider != 'apple_vision')
                FTextField(
                  control: .managed(controller: _modelController),
                  label: const Text('Model Name (optional override)'),
                  hint: switch (_provider) {
                    'lmstudio' => 'google/gemma-4-e4b',
                    'ollama' => 'qwen2.5vl:7b',
                    'mlx_vlm' => 'mlx-community/Qwen2.5-VL-7B-Instruct-4bit',
                    'gemini' => 'gemini-2.5-flash',
                    'openai' => 'gpt-4o-mini',
                    _ => '',
                  },
                ),
              if (_provider == 'gemini' || _provider == 'openai') ...[
                FTextField.password(
                  control: .managed(controller: _apiKeyController),
                  label: Text('${_provider == 'gemini' ? 'Gemini' : 'OpenAI'} API Key (kept in memory only)'),
                  hint: 'Paste API key...',
                ),
                FSwitch(
                  label: const Text('PII Privacy Gate (block faces & sensitive IDs from cloud)'),
                  value: _respectPiiGate,
                  onChange: (v) => setState(() => _respectPiiGate = v),
                ),
              ],
              Text(
                'Thumbnails are resized locally before analysis. API keys are never written to disk.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
              Row(
                mainAxisAlignment: .end,
                spacing: 8,
                children: [
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: _probe,
                    child: const Text('Re-check Local Tools'),
                  ),
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: _save,
                    child: const Text('Save AI Config'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _providerChip(String id, String label) => FButton(
    variant: _provider == id ? .primary : .outline,
    size: .xs,
    mainAxisSize: .min,
    onPress: () => setState(() => _provider = id),
    child: Text(label),
  );
}
