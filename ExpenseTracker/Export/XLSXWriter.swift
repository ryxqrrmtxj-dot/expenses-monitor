import Foundation

enum XLSXStyle: Int {
    case plain = 0, bold, title, header, euro, euroBold, date
}

enum XLSXValue: Equatable {
    case string(String)
    case number(Decimal)
    case date(Int)                          // Excel serial (date only)
    case formula(String, cached: Decimal)
}

struct XLSXCell: Equatable {
    var value: XLSXValue
    var style: XLSXStyle = .plain
}

struct XLSXSheet {
    var name: String
    var columnWidths: [Double] = [14, 22, 34, 14]
    /// row (1-based) -> column (1-based) -> cell
    var cells: [Int: [Int: XLSXCell]] = [:]

    mutating func set(_ row: Int, _ col: Int, _ value: XLSXValue, _ style: XLSXStyle = .plain) {
        cells[row, default: [:]][col] = XLSXCell(value: value, style: style)
    }

    func cell(_ row: Int, _ col: Int) -> XLSXCell? { cells[row]?[col] }
}

struct XLSXWorkbook {
    var sheets: [XLSXSheet]
}

enum XLSXWriter {
    static func columnLetter(_ n: Int) -> String {
        var n = n
        var s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(UnicodeScalar(UInt8(65 + r))) + s
            n = (n - 1) / 26
        }
        return s
    }

    static func escape(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&apos;"
            default:
                if scalar.value < 0x20 && scalar != "\t" && scalar != "\n" && scalar != "\r" { continue }
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// Excel 1900 date serial for the calendar day of `date` (e.g. 01.12.2026 -> 46357).
    static func dateSerial(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let day = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day))!
        let epoch = utc.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        return Int((day.timeIntervalSince(epoch) / 86400).rounded())
    }

    // MARK: - Package

    static func makeData(_ workbook: XLSXWorkbook, created: Date = Date()) -> Data {
        var strings: [String] = []
        var stringIndex: [String: Int] = [:]
        func sst(_ s: String) -> Int {
            if let i = stringIndex[s] { return i }
            strings.append(s)
            stringIndex[s] = strings.count - 1
            return strings.count - 1
        }

        let sheetXML = workbook.sheets.map { sheetXML($0, sst: sst) }
        let n = workbook.sheets.count

        var entries: [ZipWriter.Entry] = []
        func add(_ name: String, _ xml: String) { entries.append(.init(name: name, data: Data(xml.utf8))) }
        let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"

        var ct = header + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        ct += "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        ct += "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        ct += "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
        for i in 1...max(n, 1) where i <= n {
            ct += "<Override PartName=\"/xl/worksheets/sheet\(i).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        ct += "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>"
        ct += "<Override PartName=\"/xl/sharedStrings.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml\"/>"
        ct += "<Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/>"
        ct += "<Override PartName=\"/docProps/app.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.extended-properties+xml\"/>"
        ct += "</Types>"
        add("[Content_Types].xml", ct)

        add("_rels/.rels", header + """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>\
        <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>\
        </Relationships>
        """)

        let iso = ISO8601DateFormatter().string(from: created)
        add("docProps/app.xml", header + "<Properties xmlns=\"http://schemas.openxmlformats.org/officeDocument/2006/extended-properties\"><Application>Expense Tracker</Application></Properties>")
        add("docProps/core.xml", header + "<cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:dcterms=\"http://purl.org/dc/terms/\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\"><dc:creator>Expense Tracker</dc:creator><dcterms:created xsi:type=\"dcterms:W3CDTF\">\(iso)</dcterms:created><dcterms:modified xsi:type=\"dcterms:W3CDTF\">\(iso)</dcterms:modified></cp:coreProperties>")

        var wb = header + "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets>"
        for (i, s) in workbook.sheets.enumerated() {
            wb += "<sheet name=\"\(escape(s.name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
        }
        wb += "</sheets><calcPr calcId=\"191029\" fullCalcOnLoad=\"1\"/></workbook>"
        add("xl/workbook.xml", wb)

        var rels = header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        for i in 0..<n {
            rels += "<Relationship Id=\"rId\(i + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(i + 1).xml\"/>"
        }
        rels += "<Relationship Id=\"rId\(n + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        rels += "<Relationship Id=\"rId\(n + 2)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings\" Target=\"sharedStrings.xml\"/>"
        rels += "</Relationships>"
        add("xl/_rels/workbook.xml.rels", rels)

        add("xl/styles.xml", header + stylesXML)

        for (i, xml) in sheetXML.enumerated() { add("xl/worksheets/sheet\(i + 1).xml", header + xml) }

        var sx = header + "<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"\(strings.count)\" uniqueCount=\"\(strings.count)\">"
        for s in strings { sx += "<si><t xml:space=\"preserve\">\(escape(s))</t></si>" }
        sx += "</sst>"
        add("xl/sharedStrings.xml", sx)

        return ZipWriter.archive(entries: entries, date: created)
    }

    private static func sheetXML(_ sheet: XLSXSheet, sst: (String) -> Int) -> String {
        var xml = "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
        if !sheet.columnWidths.isEmpty {
            xml += "<cols>"
            for (i, w) in sheet.columnWidths.enumerated() {
                xml += "<col min=\"\(i + 1)\" max=\"\(i + 1)\" width=\"\(w)\" customWidth=\"1\"/>"
            }
            xml += "</cols>"
        }
        xml += "<sheetData>"
        for row in sheet.cells.keys.sorted() {
            xml += "<row r=\"\(row)\">"
            let cols = sheet.cells[row]!
            for col in cols.keys.sorted() {
                let cell = cols[col]!
                let ref = "\(columnLetter(col))\(row)"
                let s = cell.style == .plain ? "" : " s=\"\(cell.style.rawValue)\""
                switch cell.value {
                case .string(let text):
                    xml += "<c r=\"\(ref)\"\(s) t=\"s\"><v>\(sst(text))</v></c>"
                case .number(let d):
                    xml += "<c r=\"\(ref)\"\(s)><v>\(d)</v></c>"
                case .date(let serial):
                    xml += "<c r=\"\(ref)\"\(s)><v>\(serial)</v></c>"
                case .formula(let f, let cached):
                    xml += "<c r=\"\(ref)\"\(s)><f>\(escape(f))</f><v>\(cached)</v></c>"
                }
            }
            xml += "</row>"
        }
        xml += "</sheetData></worksheet>"
        return xml
    }

    private static let stylesXML = """
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\
    <numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0.00\\ &quot;€&quot;"/><numFmt numFmtId="165" formatCode="dd.mm.yyyy"/></numFmts>\
    <fonts count="3">\
    <font><sz val="11"/><name val="Calibri"/><family val="2"/></font>\
    <font><b/><sz val="11"/><name val="Calibri"/><family val="2"/></font>\
    <font><b/><sz val="14"/><name val="Calibri"/><family val="2"/></font>\
    </fonts>\
    <fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>\
    <fill><patternFill patternType="solid"><fgColor rgb="FFD9D9D9"/><bgColor indexed="64"/></patternFill></fill></fills>\
    <borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>\
    <border><left/><right/><top/><bottom style="thin"><color auto="1"/></bottom><diagonal/></border></borders>\
    <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>\
    <cellXfs count="7">\
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\
    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>\
    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>\
    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>\
    <xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\
    <xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>\
    <xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\
    </cellXfs>\
    <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>\
    </styleSheet>
    """
}
