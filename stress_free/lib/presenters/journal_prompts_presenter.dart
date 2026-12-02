import '../models/journal_writing_prompt.dart';

/// Supplies offline prompts and adds a chosen question without replacing text.
class JournalPromptsPresenter {
  List<JournalWritingPrompt> get prompts => journalWritingPrompts;

  String applyPrompt(String existingText, int promptIndex) {
    final question = prompts[promptIndex].question;
    final separator = existingText.isEmpty ? '' : '\n\n';
    return '$existingText$separator$question\n\n';
  }
}
