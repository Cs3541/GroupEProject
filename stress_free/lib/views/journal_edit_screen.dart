import 'package:flutter/material.dart';

import '../models/journal_preferences_store.dart';
import '../models/journal_store.dart';
import '../presenters/journal_favorite_presenter.dart';
import '../presenters/journal_prompts_presenter.dart';

String? validatedDate(String value) {
  final dateText = value.trim();
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateText);
  if (match == null) return null;

  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (year < 1) return null;

  final parsed = DateTime(year, month, day);
  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    return null;
  }
  return dateText;
}

class JournalEditorScreen extends StatefulWidget {
  const JournalEditorScreen({
    super.key,
    required this.store,
    required this.initialDate,
    required this.initialText,
    this.font = JournalFont.roboto,
  });

  final JournalStore store;
  final String initialDate;
  final String initialText;
  final JournalFont font;

  @override
  State<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends State<JournalEditorScreen> {
  late final TextEditingController _dateController;
  late final TextEditingController _entryController;
  late final JournalFavoritePresenter _favorite;
  final JournalPromptsPresenter _prompts = JournalPromptsPresenter();
  final FocusNode _entryFocus = FocusNode();
  bool _saving = false;
  int? _stressRating;
  bool _ratingChanged = false;
  bool _loadingRating = true;
  bool _ratingLoadFailed = false;

  @override
  void initState() {
    super.initState();

    _dateController = TextEditingController(text: widget.initialDate);

    _entryController = TextEditingController(text: widget.initialText);

    _favorite = JournalFavoritePresenter(store: widget.store)
      ..addListener(_onFavoriteChanged);
    _favorite.load(widget.initialDate);
    _loadStressRating();
  }

  void _onFavoriteChanged() => setState(() {});

  Future<void> _showWritingPrompts() async {
    FocusScope.of(context).unfocus();
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          key: const ValueKey('writing-prompts-sheet'),
          height: MediaQuery.sizeOf(sheetContext).height * 0.65,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Writing Prompts',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close writing prompts',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text('Choose a prompt to add it below your writing.'),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: _prompts.prompts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final prompt = _prompts.prompts[index];
                    return ListTile(
                      title: Text(prompt.question),
                      subtitle: Text(prompt.topic),
                      onTap: () => Navigator.of(sheetContext).pop(index),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null || _saving) return;
    final text = _prompts.applyPrompt(_entryController.text, selected);
    _entryController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _entryFocus.requestFocus();
  }

  Future<void> _loadStressRating() async {
    setState(() {
      _loadingRating = true;
      _ratingLoadFailed = false;
    });
    try {
      final rating = await widget.store.loadStressRating(widget.initialDate);

      if (!mounted) return;

      setState(() {
        _stressRating = rating;
        _loadingRating = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadingRating = false;
        _ratingLoadFailed = true;
      });
    }
  }

  Future<void> _saveAndGoBack() async {
    if (_saving || _loadingRating || _favorite.loading) return;

    // A date is the document identity, shared by text, favorites and statistics.
    // Choose dates on the journal list; editing must never move or copy data.
    final date = validatedDate(widget.initialDate);
    if (date == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid date as YYYY-MM-DD.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.store.saveEntry(
        date,
        _entryController.text,
        stressRating: _ratingChanged ? _stressRating : null,
        isFavorite: _favorite.valueForSave,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save entry: $error')));
    }
  }

  @override
  void dispose() {
    _favorite.removeListener(_onFavoriteChanged);
    _favorite.dispose();
    _entryFocus.dispose();
    _dateController.dispose();
    _entryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      // Also intercept the Android system Back button to save the entry.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _saveAndGoBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Save and go back',
            icon: const Icon(Icons.arrow_back),
            onPressed: _saving ? null : _saveAndGoBack,
          ),
          title: const Text('Journal Entry'),
          actions: [
            IconButton(
              tooltip: 'Writing Prompts',
              icon: const Icon(Icons.lightbulb_outline),
              onPressed: _saving ? null : _showWritingPrompts,
            ),
            IconButton(
              tooltip: _favorite.isFavorite
                  ? 'Remove from favorites'
                  : 'Add to favorites',
              isSelected: _favorite.isFavorite,
              icon: const Icon(Icons.star_border),
              selectedIcon: const Icon(Icons.star),
              onPressed: _saving || !_favorite.canToggle
                  ? null
                  : _favorite.toggle,
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_favorite.message != null)
                Row(
                  children: [
                    Expanded(child: Text(_favorite.message!)),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _favorite.load(widget.initialDate),
                      child: const Text('Retry favorite status'),
                    ),
                  ],
                ),
              TextField(
                controller: _dateController,
                readOnly: true,
                style: TextStyle(fontFamily: widget.font.family),
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Date (YYYY-MM-DD)',
                  helperText: 'To write for another date, select it in the journal list.',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: TextField(
                  controller: _entryController,
                  focusNode: _entryFocus,
                  style: TextStyle(fontFamily: widget.font.family),
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Write your thoughts here...',
                  ),
                ),
              ),
              if (_saving) const LinearProgressIndicator(),

              const SizedBox(height: 16),

              const Text(
                'How stressed do you feel today?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 8),

              if (_loadingRating) const LinearProgressIndicator(),
              if (_ratingLoadFailed)
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Could not load stress rating. Saving text will keep your stored rating.',
                      ),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _loadStressRating,
                      child: const Text('Retry stress rating'),
                    ),
                  ],
                ),
              Text(
                _ratingLoadFailed
                    ? 'Stress Level: unavailable'
                    : _stressRating == null
                    ? 'Stress Level: not selected'
                    : 'Stress Level: $_stressRating / 10',
                style: const TextStyle(fontSize: 16),
              ),

              Slider(
                value: (_stressRating ?? 5).toDouble(),
                min: 0,
                max: 10,
                divisions: 10,
                label: _stressRating?.toString() ?? 'Select a rating',
                onChanged: _saving || _loadingRating || _ratingLoadFailed
                    ? null
                    : (value) {
                        setState(() {
                          _stressRating = value.round();
                          _ratingChanged = true;
                        });
                      },
              ),

              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0 - No Stress'),
                  Text('10 - Extremely Stressed'),
                ],
              ),

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
