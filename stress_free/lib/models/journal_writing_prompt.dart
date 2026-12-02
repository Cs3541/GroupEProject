/// Bundled reflection questions; no network or account is needed to use them.
class JournalWritingPrompt {
  const JournalWritingPrompt({required this.topic, required this.question});

  final String topic;
  final String question;
}

const journalWritingPrompts = <JournalWritingPrompt>[
  JournalWritingPrompt(
    topic: 'Reflection',
    question:
        'What moment from today stands out, and why does it matter to you?',
  ),
  JournalWritingPrompt(
    topic: 'Gratitude',
    question: 'What are three small things you feel grateful for today?',
  ),
  JournalWritingPrompt(
    topic: 'Stress management',
    question: 'What is weighing on your mind, and what is one part you can influence?',
  ),
  JournalWritingPrompt(
    topic: 'Personal growth',
    question: 'What did you learn about yourself during a recent challenge?',
  ),
  JournalWritingPrompt(
    topic: 'Positive experiences',
    question: 'Describe a recent moment of joy and what made it special.',
  ),
  JournalWritingPrompt(
    topic: 'Reflection',
    question:
        'Which emotion showed up most today, and what might it be telling you?',
  ),
  JournalWritingPrompt(
    topic: 'Gratitude',
    question: 'Who helped you recently, and how did their support affect you?',
  ),
  JournalWritingPrompt(
    topic: 'Stress management',
    question: 'When did you feel most at ease today, and how could you make space for that again?',
  ),
  JournalWritingPrompt(
    topic: 'Personal growth',
    question: 'What is one small step you could take toward something that matters to you?',
  ),
  JournalWritingPrompt(
    topic: 'Positive experiences',
    question: 'What is something you handled well that you want to give yourself credit for?',
  ),
  JournalWritingPrompt(
    topic: 'Stress management',
    question:
        'What would you say to a friend feeling the way you do right now?',
  ),
  JournalWritingPrompt(
    topic: 'Gratitude',
    question: 'What ordinary comfort or experience would you like to appreciate more?',
  ),
];
