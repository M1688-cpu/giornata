/// Facts read from an imported file's name.
///
/// `艺术家《作品名》` puts the artist and title apart; a trailing
/// `（1906）` / `(1906)` used to tell same-named works apart becomes the
/// year. Any other name is the title as is.
class ImportNameFacts {
  const ImportNameFacts(this.title, {this.artist, this.year});

  final String title;
  final String? artist;
  final String? year;
}

final _pattern = RegExp(r'^(.+?)\s*《(.+)》\s*(?:[（(]\s*(\d{3,4})\s*[)）])?\s*$');

ImportNameFacts parseImportName(String name) {
  final m = _pattern.firstMatch(name.trim());
  if (m == null) return ImportNameFacts(name);
  final artist = m.group(1)!.trim();
  final title = m.group(2)!.trim();
  if (artist.isEmpty || title.isEmpty) return ImportNameFacts(name);
  return ImportNameFacts(title, artist: artist, year: m.group(3));
}
