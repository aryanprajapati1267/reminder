import 'dart:io';

String escapeXml(String text) {
  return text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

class DocxBuilder {
  final StringBuffer _body = StringBuffer();

  void addTitle(String text, {String? subtitle}) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:pStyle w:val="Title"/>
        <w:jc w:val="center"/>
        <w:spacing w:before="720" w:after="240"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:b/>
          <w:sz w:val="56"/>
          <w:szCs w:val="56"/>
          <w:color w:val="4F46E5"/>
        </w:rPr>
        <w:t>${escapeXml(text)}</w:t>
      </w:r>
    </w:p>
''');
    if (subtitle != null) {
      _body.write('''
    <w:p>
      <w:pPr>
        <w:pStyle w:val="Subtitle"/>
        <w:jc w:val="center"/>
        <w:spacing w:before="0" w:after="480"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:i/>
          <w:sz w:val="26"/>
          <w:szCs w:val="26"/>
          <w:color w:val="64748B"/>
        </w:rPr>
        <w:t>${escapeXml(subtitle)}</w:t>
      </w:r>
    </w:p>
''');
    }
  }

  void addHeading1(String text) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:pStyle w:val="Heading1"/>
        <w:spacing w:before="480" w:after="160"/>
        <w:pBdr>
          <w:bottom w:val="single" w:sz="12" w:space="4" w:color="4F46E5"/>
        </w:pBdr>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:b/>
          <w:sz w:val="36"/>
          <w:szCs w:val="36"/>
          <w:color w:val="4F46E5"/>
        </w:rPr>
        <w:t>${escapeXml(text)}</w:t>
      </w:r>
    </w:p>
''');
  }

  void addHeading2(String text) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:pStyle w:val="Heading2"/>
        <w:spacing w:before="360" w:after="120"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:b/>
          <w:sz w:val="28"/>
          <w:szCs w:val="28"/>
          <w:color w:val="1E293B"/>
        </w:rPr>
        <w:t>${escapeXml(text)}</w:t>
      </w:r>
    </w:p>
''');
  }

  void addHeading3(String text) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:pStyle w:val="Heading3"/>
        <w:spacing w:before="240" w:after="80"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:b/>
          <w:sz w:val="24"/>
          <w:szCs w:val="24"/>
          <w:color w:val="334155"/>
        </w:rPr>
        <w:t>${escapeXml(text)}</w:t>
      </w:r>
    </w:p>
''');
  }

  void addHeading4(String text) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:spacing w:before="180" w:after="60"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:b/>
          <w:sz w:val="22"/>
          <w:szCs w:val="22"/>
          <w:color w:val="475569"/>
        </w:rPr>
        <w:t>${escapeXml(text)}</w:t>
      </w:r>
    </w:p>
''');
  }

  void addParagraph(String text, {bool bold = false, bool italic = false, String color = "334155"}) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:spacing w:before="60" w:after="120" w:line="276" w:lineRule="auto"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          ${bold ? '<w:b/>' : ''}
          ${italic ? '<w:i/>' : ''}
          <w:sz w:val="22"/>
          <w:szCs w:val="22"/>
          <w:color w:val="$color"/>
        </w:rPr>
        <w:t xml:space="preserve">${escapeXml(text)}</w:t>
      </w:r>
    </w:p>
''');
  }

  void addBullet(String label, String content) {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:pStyle w:val="ListParagraph"/>
        <w:ind w:left="480" w:hanging="240"/>
        <w:spacing w:before="40" w:after="80"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:b/>
          <w:sz w:val="22"/>
          <w:szCs w:val="22"/>
          <w:color w:val="1E293B"/>
        </w:rPr>
        <w:t xml:space="preserve">•  ${escapeXml(label)}: </w:t>
      </w:r>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
          <w:sz w:val="22"/>
          <w:szCs w:val="22"/>
          <w:color w:val="334155"/>
        </w:rPr>
        <w:t xml:space="preserve">${escapeXml(content)}</w:t>
      </w:r>
    </w:p>
''');
  }

  void addCodeBlock(String code) {
    final lines = code.split('\n');
    _body.write('''
    <w:tbl>
      <w:tblPr>
        <w:tblW w:w="5000" w:type="pct"/>
        <w:tblBorders>
          <w:top w:val="single" w:sz="6" w:space="0" w:color="CBD5E1"/>
          <w:left w:val="single" w:sz="18" w:space="0" w:color="6366F1"/>
          <w:bottom w:val="single" w:sz="6" w:space="0" w:color="CBD5E1"/>
          <w:right w:val="single" w:sz="6" w:space="0" w:color="CBD5E1"/>
        </w:tblBorders>
        <w:tblCellMar>
          <w:top w:w="120" w:type="dxa"/>
          <w:left w:w="180" w:type="dxa"/>
          <w:bottom w:w="120" w:type="dxa"/>
          <w:right w:w="180" w:type="dxa"/>
        </w:tblCellMar>
      </w:tblPr>
      <w:tr>
        <w:tc>
          <w:tcPr>
            <w:shd w:val="clear" w:color="auto" w:fill="F8FAFC"/>
          </w:tcPr>
''');
    for (final line in lines) {
      _body.write('''
          <w:p>
            <w:pPr>
              <w:spacing w:before="20" w:after="20"/>
            </w:pPr>
            <w:r>
              <w:rPr>
                <w:rFonts w:ascii="Consolas" w:hAnsi="Consolas"/>
                <w:sz w:val="18"/>
                <w:szCs w:val="18"/>
                <w:color w:val="0F172A"/>
              </w:rPr>
              <w:t xml:space="preserve">${escapeXml(line)}</w:t>
            </w:r>
          </w:p>
''');
    }
    _body.write('''
        </w:tc>
      </w:tr>
    </w:tbl>
    <w:p><w:pPr><w:spacing w:before="60" w:after="60"/></w:pPr></w:p>
''');
  }

  void addCallout(String title, String content, {String color = "4F46E5", String fill = "EEF2FF"}) {
    _body.write('''
    <w:tbl>
      <w:tblPr>
        <w:tblW w:w="5000" w:type="pct"/>
        <w:tblBorders>
          <w:top w:val="none"/>
          <w:left w:val="single" w:sz="24" w:space="0" w:color="$color"/>
          <w:bottom w:val="none"/>
          <w:right w:val="none"/>
        </w:tblBorders>
        <w:tblCellMar>
          <w:top w:w="140" w:type="dxa"/>
          <w:left w:w="200" w:type="dxa"/>
          <w:bottom w:w="140" w:type="dxa"/>
          <w:right w:w="200" w:type="dxa"/>
        </w:tblCellMar>
      </w:tblPr>
      <w:tr>
        <w:tc>
          <w:tcPr>
            <w:shd w:val="clear" w:color="auto" w:fill="$fill"/>
          </w:tcPr>
          <w:p>
            <w:pPr><w:spacing w:before="40" w:after="40"/></w:pPr>
            <w:r>
              <w:rPr>
                <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
                <w:b/>
                <w:sz w:val="22"/>
                <w:szCs w:val="22"/>
                <w:color w:val="$color"/>
              </w:rPr>
              <w:t xml:space="preserve">${escapeXml(title)}: </w:t>
            </w:r>
            <w:r>
              <w:rPr>
                <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
                <w:sz w:val="22"/>
                <w:szCs w:val="22"/>
                <w:color w:val="1E293B"/>
              </w:rPr>
              <w:t xml:space="preserve">${escapeXml(content)}</w:t>
            </w:r>
          </w:p>
        </w:tc>
      </w:tr>
    </w:tbl>
    <w:p><w:pPr><w:spacing w:before="60" w:after="60"/></w:pPr></w:p>
''');
  }

  void addSectionBreak() {
    _body.write('''
    <w:p>
      <w:pPr>
        <w:spacing w:before="240" w:after="240"/>
        <w:pBdr>
          <w:bottom w:val="single" w:sz="6" w:space="8" w:color="E2E8F0"/>
        </w:pBdr>
      </w:pPr>
    </w:p>
''');
  }

  void addPageBreak() {
    _body.write('''
    <w:p>
      <w:r>
        <w:br w:type="page"/>
      </w:r>
    </w:p>
''');
  }

  void addExplainingBlock({
    required String code,
    required String whatItMeans,
    required String whyItIsUsed,
    required String whereItIsUsed,
    required String whatHappensWhenRuns,
    required String whatHappensIfRemoved,
  }) {
    addHeading4('Code Segment:');
    addCodeBlock(code);
    addBullet('What it means', whatItMeans);
    addBullet('Why it is used', whyItIsUsed);
    addBullet('Where it is used', whereItIsUsed);
    addBullet('What happens when it runs', whatHappensWhenRuns);
    addBullet('What happens if it is removed', whatHappensIfRemoved);
    _body.write('<w:p><w:pPr><w:spacing w:before="40" w:after="80"/></w:pPr></w:p>');
  }

  String buildDocumentXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
            xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <w:body>
${_body.toString()}
    <w:sectPr>
      <w:pgSz w:w="12240" w:h="15840"/>
      <w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/>
      <w:cols w:space="720"/>
      <w:docGrid w:linePitch="360"/>
    </w:sectPr>
  </w:body>
</w:document>''';
  }
}
