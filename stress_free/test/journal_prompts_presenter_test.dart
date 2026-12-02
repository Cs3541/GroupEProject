import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/presenters/journal_prompts_presenter.dart';

void main() {
  final presenter = JournalPromptsPresenter();

  test(
    'offline catalog offers at least ten unique prompts across the five themes',
    () {
      expect(presenter.prompts.length, greaterThanOrEqualTo(10));
      final questions = presenter.prompts
          .map((prompt) => prompt.question)
          .toSet();
      expect(questions, hasLength(presenter.prompts.length));
      expect(questions.every((question) => question.trim().isNotEmpty), isTrue);
      expect(
        presenter.prompts.map((prompt) => prompt.topic).toSet(),
        containsAll([
          'Reflection',
          'Gratitude',
          'Stress management',
          'Personal growth',
          'Positive experiences',
        ]),
      );
    },
  );

  test(
    'any prompt can start an empty reflection with space for the response',
    () {
      for (var index = 0; index < presenter.prompts.length; index++) {
        expect(
          presenter.applyPrompt('', index),
          '${presenter.prompts[index].question}\n\n',
        );
      }
    },
  );

  test(
    'selecting prompts preserves every character of the existing writing',
    () {
      const original = 'My own reflection 🌱\nKeep these lines and spaces.  \n';
      final first = presenter.applyPrompt(original, 0);
      final second = presenter.applyPrompt(first, 1);
      expect(first, startsWith(original));
      expect(second, startsWith(first));
      expect(second, contains(presenter.prompts[0].question));
      expect(second, endsWith('${presenter.prompts[1].question}\n\n'));
    },
  );
}
