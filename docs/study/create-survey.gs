/**
 * Creates the Attune Stage 3 post-session survey as a Google Form.
 *
 * How to use:
 * 1. Open https://script.google.com and choose New project.
 * 2. Replace the editor contents with this file and click Save.
 * 3. Choose createAttuneSurvey in the function menu, click Run, and allow access when asked.
 * 4. Open View → Logs (or Execution log) for the participant link and the edit link.
 * The form appears in your Google Drive. Edit any wording there afterwards.
 */
function createAttuneSurvey() {
  const form = FormApp.create('Attune: post-session survey');
  form.setDescription(
    'Thank you for trying Attune. This survey takes about 8 minutes. ' +
    'All health records in the app were fictional, and we do not ask for your name or email. ' +
    'Please answer based on what you just experienced; there are no right or wrong answers.'
  );
  form.setCollectEmail(false);
  form.setProgressBar(true);
  form.setShowLinkToRespondAgain(false);
  form.setConfirmationMessage('Thank you! Your responses have been recorded.');

  const agree = ['Strongly disagree', 'Disagree', 'Neutral', 'Agree', 'Strongly agree'];

  // ---------- Section 1: About you ----------
  form.addTextItem()
    .setTitle('Participant code')
    .setHelpText('The researcher will give you this code, for example P3.')
    .setRequired(true);

  form.addMultipleChoiceItem()
    .setTitle('Age range')
    .setChoiceValues(['18–24', '25–34', '35–44', '45–54', '55 or older', 'Prefer not to say'])
    .setRequired(true);

  form.addMultipleChoiceItem()
    .setTitle('How often do you check health or fitness data from a wearable or phone?')
    .setChoiceValues(['Daily', 'A few times a week', 'A few times a month', 'Rarely', 'Never'])
    .setRequired(true);

  form.addCheckboxItem()
    .setTitle('Which devices or apps do you use? (Select all that apply)')
    .setChoiceValues(['Apple Watch / Apple Health', 'Fitbit', 'Oura', 'Garmin', 'Whoop', 'Samsung Health', 'Phone only', 'None'])
    .showOtherOption(true);

  form.addCheckboxItem()
    .setTitle('Which kinds of data do you track? (Select all that apply)')
    .setChoiceValues(['Sleep', 'Steps or activity', 'Menstrual cycle', 'Heart rate', 'Workouts', 'None'])
    .showOtherOption(true);

  form.addMultipleChoiceItem()
    .setTitle('Have you used an AI assistant (for example ChatGPT, Claude, or a built-in app assistant) to ask about your health data?')
    .setChoiceValues(['Yes, often', 'Yes, a few times', 'No'])
    .setRequired(true);

  // ---------- Section 2: Tasks ----------
  form.addPageBreakItem()
    .setTitle('The tasks you tried')
    .setHelpText('Think about the tasks from the session.');

  form.addGridItem()
    .setTitle('How confident are you that you completed each task correctly?')
    .setRows([
      'Explaining what the heatmap numbers, colors and dashes mean',
      'Setting aside the deadline nights while keeping the original sleep log',
      'Finding where the change showed up in the month and year, and finding the original 62 score again',
      'Ending the deadline adjustment early (and explaining how Undo differs)',
      'Adjusting the step reminder for a leg injury without keeping your exact wording',
    ])
    .setColumns(['1 Not at all', '2', '3', '4', '5 Completely'])
    .setRequired(true);

  form.addScaleItem()
    .setTitle('How confident are you that only the dates you intended were changed?')
    .setBounds(1, 5)
    .setLabels('Not at all confident', 'Completely confident')
    .setRequired(true);

  // ---------- Section 3: Your experience ----------
  form.addPageBreakItem()
    .setTitle('Your experience with Attune');

  form.addGridItem()
    .setTitle('Understanding and control')
    .setRows([
      'I understood what the numbers and colors on the heatmap meant.',
      'Before applying a change, I could tell which records would be affected.',
      'I could see how my change affected my usual values and trends.',
      'I could easily find my original records after making a change.',
      'I felt in control of what Attune changed.',
      'I understood the difference between ending an adjustment early and undoing it.',
      'The amount of text on each screen felt right.',
    ])
    .setColumns(agree)
    .setRequired(true);

  form.addGridItem()
    .setTitle('The AI suggestions')
    .setRows([
      'The suggested reason and dates matched what I meant.',
      'The follow-up question (if you saw one) helped get the dates right.',
      'It was clear which parts came from AI and which did not.',
      'I could easily change or ignore the AI suggestion.',
      'The answers in Ask Attune were helpful.',
      'I would trust Attune to interpret context about my own health data.',
    ])
    .setColumns(agree)
    .setRequired(true);

  form.addCheckboxItem()
    .setTitle('Which parts were most useful? (Select up to three)')
    .setChoiceValues([
      'Heatmap with original and counted views',
      'Not Typical: adding context to a record',
      'AI-suggested reason and dates',
      'Before/after preview of the change',
      'Memory: edit, extend, end early or undo',
      'Ask Attune',
      'Pausing reminders during a hard period',
    ])
    .setValidation(FormApp.createCheckboxValidation().requireSelectAtMost(3).build());

  form.addMultipleChoiceItem()
    .setTitle('Which part was the most confusing?')
    .setChoiceValues([
      'Heatmap',
      'Adding context (Not Typical)',
      'Choosing dates',
      'Reviewing the change before applying',
      'Memory (edit, end early, undo)',
      'Ask Attune',
      'Nothing was confusing',
    ])
    .showOtherOption(true);

  form.addMultipleChoiceItem()
    .setTitle('If Attune worked with your real health data, how likely would you be to use the Not Typical feature?')
    .setChoiceValues(['Very likely', 'Somewhat likely', 'Not sure', 'Somewhat unlikely', 'Very unlikely'])
    .setRequired(true);

  // ---------- Section 4: Overall usability (System Usability Scale) ----------
  form.addPageBreakItem()
    .setTitle('Overall usability')
    .setHelpText('Ten standard statements about the app as a whole (System Usability Scale).');

  form.addGridItem()
    .setTitle('Please rate each statement about Attune.')
    .setRows([
      'I think that I would like to use this system frequently.',
      'I found the system unnecessarily complex.',
      'I thought the system was easy to use.',
      'I think that I would need the support of a technical person to be able to use this system.',
      'I found the various functions in this system were well integrated.',
      'I thought there was too much inconsistency in this system.',
      'I would imagine that most people would learn to use this system very quickly.',
      'I found the system very cumbersome to use.',
      'I felt very confident using the system.',
      'I needed to learn a lot of things before I could get going with this system.',
    ])
    .setColumns(agree)
    .setRequired(true);

  // ---------- Section 5: In your own words ----------
  form.addPageBreakItem()
    .setTitle('In your own words');

  form.addParagraphTextItem()
    .setTitle('What was the most helpful part of Attune, and why?');

  form.addParagraphTextItem()
    .setTitle('Was there a moment when you were unsure what to do or what had changed? Please describe it.');

  form.addParagraphTextItem()
    .setTitle('Did anything about the AI suggestions surprise you or make you hesitate?');

  form.addParagraphTextItem()
    .setTitle('Do you have any concerns about an app interpreting the context of your health data?');

  form.addParagraphTextItem()
    .setTitle('If you could change one thing about Attune, what would it be?');

  Logger.log('Participant link: ' + form.getPublishedUrl());
  Logger.log('Edit link: ' + form.getEditUrl());
}
