String? validateEntry(String kind, Map<String, dynamic> d) {
  const schemas = {
    'subject': {'title', 'color', 'goal'},
    'task': {'title', 'subjectId', 'due', 'priority', 'done', 'notes'},
    'card': {'question', 'answer', 'subjectId', 'due', 'reviews'},
    'session': {'title', 'subjectId', 'date', 'minutes', 'notes'},
    'plan': {'title', 'subjectId', 'date', 'time', 'minutes'},
  };
  final fields = schemas[kind];
  if (fields == null ||
      d.length != fields.length ||
      !d.keys.every(fields.contains)) {
    return 'Incorrect fields for this record.';
  }
  for (final key in [
    'title',
    'question',
    'answer',
    'subjectId',
    'notes',
    'due',
    'date',
    'time',
    'priority',
    'color',
  ]) {
    if (d.containsKey(key) && d[key] is! String) {
      return 'Invalid value for $key.';
    }
  }

  final label = kind == 'card' ? 'question' : 'title';
  if ('${d[label] ?? ''}'.trim().isEmpty || '${d[label]}'.length > 200) {
    return 'Enter a $label of 1 to 200 characters.';
  }
  if (kind == 'card' &&
      ('${d['answer'] ?? ''}'.trim().isEmpty ||
          '${d['answer']}'.length > 2000)) {
    return 'Enter an answer of 1 to 2000 characters.';
  }
  if ('${d['notes'] ?? ''}'.length > 2000) {
    return 'Notes must be at most 2000 characters.';
  }
  for (final field in ['due', 'date']) {
    if (d.containsKey(field)) {
      final date = DateTime.tryParse('${d[field]}');
      if (date == null ||
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}' !=
              d[field] ||
          date.year < 2000 ||
          date.year > 2100) {
        return 'Choose a valid date between 2000 and 2100.';
      }
    }
  }
  for (final field in ['goal', 'minutes', 'reviews']) {
    if (d.containsKey(field)) {
      final n = d[field];
      final min = field == 'reviews' ? 0 : 1;
      final max = field == 'goal'
          ? 10080
          : field == 'minutes'
          ? 1440
          : 1000000;
      if (n is! int || n < min || n > max) {
        return '$field must be a whole number between $min and $max.';
      }
    }
  }
  if (kind == 'task' &&
      (!['high', 'medium', 'low'].contains(d['priority']) ||
          d['done'] is! bool)) {
    return 'Choose a priority and valid completion state.';
  }
  if (kind == 'subject' &&
      !['blue', 'green', 'orange', 'purple', 'rose'].contains(d['color'])) {
    return 'Choose a subject colour.';
  }
  if (kind == 'plan' &&
      !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch('${d['time']}')) {
    return 'Time must be HH:MM.';
  }
  return null;
}
