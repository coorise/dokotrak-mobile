/// Industrial prompt normalization & technical TAG extraction
/// Ported & adapted from dokotrak_bot/src/utils/prompt_normalizer.py
class PromptNormalizer {
  /// Siemens S7 / IEC 61131-3 PLC address pattern (e.g. %I10.0, E10.0, PIW256, %QW12, A4.2)
  static final RegExp siemensAddressPattern = RegExp(
    r'(?<![A-Za-z0-9_%])(?:%?[IQEA]|P[IEQA]W|%?[IQ][WD])\s*\d+(?:\.\d+)?\b',
    caseSensitive: false,
  );

  /// ISA-5.1 instrumentation TAG pattern (e.g. 14 PDT 0901A, 3-TT-512P, PAL_14_PSL_0901_A)
  static final RegExp isaTagPattern = RegExp(
    r'\b(?:\d{1,3}[\s_-]?)?[A-Z]{2,5}[\s_-]?\d{2,5}[A-Z0-9_-]{0,4}\b',
  );

  static const Set<String> zoneStopwords = {
    'ACU',
    'HPLC',
    'ARMOIRE',
    'PLC',
    'API',
    'RAG',
    'PDF',
    'DOC',
    'DOCX',
    'CSV',
    'TAG',
    'TAGS',
    'THE',
    'AND',
    'FOR',
    'EST',
    'LES',
    'DES',
    'UNE',
    'QUE',
    'QUI',
    'QUEL',
    'QUELLE',
    'DANS',
    'POUR',
    'AVEC',
  };

  /// Bilingual FR <-> EN industrial glossary for hybrid RAG query expansion
  static const Map<String, List<String>> industrialSynonyms = {
    'pression': ['pressure', 'pt', 'pdt', 'psl', 'psh', 'psv', 'bar'],
    'pressure': ['pression', 'pt', 'pdt', 'psl', 'psh'],
    'temperature': ['température', 'tt', 'te', 'ti', 'tsl', 'tsh', 'rtd', 'pt100'],
    'température': ['temperature', 'tt', 'te', 'ti', 'rtd', 'pt100'],
    'debit': ['débit', 'flow', 'ft', 'fe', 'fi', 'fsl'],
    'débit': ['debit', 'flow', 'ft', 'fe', 'fi'],
    'niveau': ['level', 'lt', 'le', 'li', 'lsl', 'lsh'],
    'level': ['niveau', 'lt', 'le', 'li'],
    'vanne': ['valve', 'bdv', 'esdv', 'xv', 'fv', 'pv', 'solenoid'],
    'valve': ['vanne', 'bdv', 'esdv', 'xv', 'fv', 'pv'],
    'carte': ['card', 'module', 'io', 'di', 'do', 'ai', 'ao', 'slot'],
    'bornier': ['terminal', 'repere', 'repère', 'pin', 'pins', 'tb'],
    'adresse': ['address', 'adress', 'io', 'channel', 'piw', 'pew', 'pqw'],
    'capteur': ['sensor', 'transmitter', 'transmetteur', 'detector'],
    'alarme': ['alarm', 'trip', 'seuil', 'threshold', 'high', 'low'],
    'pompe': ['pump', 'motor', 'moteur'],
  };

  /// Extract technical TAGs and PLC addresses from user text.
  static List<String> extractTechnicalTags(String text) {
    final found = <String>{};

    for (final m in siemensAddressPattern.allMatches(text)) {
      final val = m.group(0)!.trim();
      if (val.length >= 3) found.add(val);
    }

    for (final m in isaTagPattern.allMatches(text)) {
      final val = m.group(0)!.trim();
      final upper = val.toUpperCase();
      if (val.length >= 4 &&
          !zoneStopwords.contains(upper) &&
          RegExp(r'\d').hasMatch(val) &&
          RegExp(r'[A-Za-z]').hasMatch(val)) {
        found.add(val);
      }
    }

    return found.toList();
  }

  /// Expand Siemens S7 / IEC 61131-3 address equivalents (%I <-> E, %Q <-> A, PIW <-> PEW <-> %IW)
  static List<String> expandSiemensEquivalents(String token) {
    final upper = token.toUpperCase().replaceAll(' ', '');
    final out = <String>{upper};

    if (upper.startsWith('%I') && !upper.startsWith('%IW')) {
      out.add('E${upper.substring(2)}');
      out.add('I${upper.substring(2)}');
    } else if (upper.startsWith('E') && RegExp(r'^E\d').hasMatch(upper)) {
      out.add('%I${upper.substring(1)}');
      out.add('I${upper.substring(1)}');
    } else if (upper.startsWith('%Q') && !upper.startsWith('%QW')) {
      out.add('A${upper.substring(2)}');
      out.add('Q${upper.substring(2)}');
    } else if (upper.startsWith('A') && RegExp(r'^A\d').hasMatch(upper)) {
      out.add('%Q${upper.substring(1)}');
      out.add('Q${upper.substring(1)}');
    } else if (upper.startsWith('PIW')) {
      final rest = upper.substring(3);
      out.addAll(['PEW$rest', '%IW$rest', 'IW$rest']);
    } else if (upper.startsWith('PEW')) {
      final rest = upper.substring(3);
      out.addAll(['PIW$rest', '%IW$rest', 'IW$rest']);
    } else if (upper.startsWith('%IW')) {
      final rest = upper.substring(3);
      out.addAll(['PIW$rest', 'PEW$rest', 'IW$rest']);
    } else if (upper.startsWith('PQW')) {
      final rest = upper.substring(3);
      out.addAll(['PAW$rest', '%QW$rest', 'QW$rest']);
    } else if (upper.startsWith('PAW')) {
      final rest = upper.substring(3);
      out.addAll(['PQW$rest', '%QW$rest', 'QW$rest']);
    } else if (upper.startsWith('%QW')) {
      final rest = upper.substring(3);
      out.addAll(['PQW$rest', 'PAW$rest', 'QW$rest']);
    }

    return out.toList();
  }

  /// Resolve anaphora / follow-up queries by inheriting tags from recent turns.
  static String resolveFollowUpQuery(
    String currentQuery,
    List<String> recentUserTurns,
  ) {
    final currentTags = extractTechnicalTags(currentQuery);
    if (currentTags.isNotEmpty) return currentQuery;

    final lower = currentQuery.toLowerCase();
    final wordCount = currentQuery.trim().split(RegExp(r'\s+')).length;
    final hasAnaphora = RegExp(
      r'\b(cet|cette|celui|celle|son|sa|ses|it|its|this|that|instrument|capteur|vanne)\b',
      caseSensitive: false,
    ).hasMatch(lower);

    if (hasAnaphora || wordCount <= 6) {
      for (final prev in recentUserTurns.reversed) {
        final prevTags = extractTechnicalTags(prev);
        if (prevTags.isNotEmpty) {
          return '$currentQuery (${prevTags.join(', ')})';
        }
      }
    }
    return currentQuery;
  }

  /// Strip French/Latin diacritics and tokenize for BM25 & lexical matching.
  static List<String> tokenizeForSearch(String text, {bool expand = true}) {
    final clean = stripAccents(text.toLowerCase());
    final rawTokens = clean
        .split(RegExp(r'[^a-z0-9%_.-]+'))
        .where((t) => t.length >= 2)
        .toList();

    if (!expand) return rawTokens;

    final expanded = <String>[...rawTokens];
    for (final tok in rawTokens) {
      final syns = industrialSynonyms[tok];
      if (syns != null) {
        expanded.addAll(syns);
      }
      if (siemensAddressPattern.hasMatch(tok)) {
        expanded.addAll(
          expandSiemensEquivalents(tok).map((e) => e.toLowerCase()),
        );
      }
    }
    return expanded;
  }

  static String stripAccents(String input) {
    const map = {
      'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a',
      'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i', 'í': 'i',
      'ô': 'o', 'ö': 'o', 'ó': 'o',
      'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u',
      'ç': 'c', 'ñ': 'n',
    };
    final sb = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      sb.write(map[ch] ?? ch);
    }
    return sb.toString();
  }
}
