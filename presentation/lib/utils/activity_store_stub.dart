DateTime? _last;

DateTime? readLastActivity() => _last;

void writeLastActivity(DateTime at) => _last = at;
