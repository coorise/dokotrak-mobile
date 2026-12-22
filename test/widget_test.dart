import 'package:flutter_test/flutter_test.dart';
import 'package:autoscan/core/security/license_codec.dart';
import 'package:autoscan/core/utils/prompt_normalizer.dart';
import 'package:autoscan/core/utils/document_parser.dart';

void main() {
  test('PromptNormalizer extracts ISA-5.1 tags and Siemens addresses', () {
    final tags = PromptNormalizer.extractTechnicalTags(
      'Check transmitter 14 PDT 0901A wired to %I10.0 and PIW256',
    );
    expect(tags, contains('%I10.0'));
    expect(tags, contains('PIW256'));
    expect(tags.any((t) => t.contains('PDT')), isTrue);
  });

  test('PromptNormalizer expands Siemens S7/IEC equivalences', () {
    final eq = PromptNormalizer.expandSiemensEquivalents('%I10.0');
    expect(eq, containsAll(['%I10.0', 'E10.0', 'I10.0']));

    final eqAnalog = PromptNormalizer.expandSiemensEquivalents('PIW256');
    expect(eqAnalog, containsAll(['PIW256', 'PEW256', '%IW256']));
  });

  test('DocumentParser chunks text preserving table headers', () {
    const sample = '''--- Section A ---
TAG | ADRESS | CARTE
14 PDT 0901A | PIW256 | AI01
3 TT 512P | %IW312 | AI04''';
    final chunks = DocumentParser.chunkText(
      text: sample,
      sourceName: 'io_list.md',
      maxChars: 120,
    );
    expect(chunks, isNotEmpty);
    expect(chunks.first.content, contains('14 PDT 0901A'));
  });

  test('LicenseCodec generates and verifies unlimited and expiring keys', () {
    final unlimitedKey = LicenseCodec.generate(unlimited: true);
    final uRes = LicenseCodec.verify(unlimitedKey);
    expect(uRes.isValid, isTrue);
    expect(uRes.isUnlimited, isTrue);

    final futureExp = DateTime.now().toUtc().add(const Duration(days: 30));
    final expKey = LicenseCodec.generate(expiresAtUtc: futureExp);
    final eRes = LicenseCodec.verify(expKey);
    expect(eRes.isValid, isTrue);
    expect(eRes.isUnlimited, isFalse);

    // Expired check with future effectiveNowUtc
    final expiredRes = LicenseCodec.verify(
      expKey,
      effectiveNowUtc: futureExp.add(const Duration(days: 2)),
    );
    expect(expiredRes.status, LicenseStatus.expired);
    expect(expiredRes.isValid, isFalse);

    // Tampered key fails signature
    final tampered = '${unlimitedKey.substring(0, unlimitedKey.length - 1)}Z';
    expect(LicenseCodec.verify(tampered).isValid, isFalse);
  });
}
