import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

struct ZipWriterTests {
    @Test func crc32Check() {
        #expect(ZipWriter.crc32(Data("123456789".utf8)) == 0xCBF43926)
    }

    @Test func endOfCentralDirectoryConsistent() {
        let entries = [ZipWriter.Entry(name: "a.txt", data: Data("hello".utf8)),
                       ZipWriter.Entry(name: "dir/ü.txt", data: Data("world!".utf8))]
        let zip = ZipWriter.archive(entries: entries)
        let eocd = zip.count - 22
        func u16(_ o: Int) -> Int { Int(zip[o]) | Int(zip[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        #expect(u32(eocd) == 0x06054b50)
        #expect(u16(eocd + 8) == 2 && u16(eocd + 10) == 2)
        let cdSize = u32(eocd + 12), cdOffset = u32(eocd + 16)
        #expect(cdOffset + cdSize == eocd)
        #expect(u32(cdOffset) == 0x02014b50)
        #expect(u32(0) == 0x04034b50)
        // Second central entry points at the second local header.
        let firstNameLen = u16(cdOffset + 28)
        let second = cdOffset + 46 + firstNameLen
        #expect(u32(second) == 0x02014b50)
        #expect(u32(u32(second + 42)) == 0x04034b50)
        #expect(u16(cdOffset + 8) & 0x0800 != 0)
    }
}

struct XLSXWriterTests {
    @Test func escaping() {
        #expect(XLSXWriter.escape("a&b<c>d\"e'f") == "a&amp;b&lt;c&gt;d&quot;e&apos;f")
    }

    @Test func columnLetters() {
        #expect(XLSXWriter.columnLetter(1) == "A")
        #expect(XLSXWriter.columnLetter(26) == "Z")
        #expect(XLSXWriter.columnLetter(27) == "AA")
        #expect(XLSXWriter.columnLetter(52) == "AZ")
        #expect(XLSXWriter.columnLetter(703) == "AAA")
    }

    @Test func dateSerial() {
        let d = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 15))!
        #expect(XLSXWriter.dateSerial(d) == 46357)
    }

    @Test func packageContainsAllParts() throws {
        var sheet = XLSXSheet(name: "A & B")
        sheet.set(1, 1, .string("x<y"))
        sheet.set(1, 2, .formula("SUM(D1:D2)", cached: 5), .euro)
        let data = XLSXWriter.makeData(XLSXWorkbook(sheets: [sheet]))
        let text = String(decoding: data, as: UTF8.self)
        for part in ["[Content_Types].xml", "_rels/.rels", "docProps/app.xml", "docProps/core.xml", "xl/workbook.xml",
                     "xl/_rels/workbook.xml.rels", "xl/styles.xml", "xl/sharedStrings.xml", "xl/worksheets/sheet1.xml"] {
            #expect(text.contains(part), "\(part)")
        }
        #expect(text.contains("fullCalcOnLoad=\"1\"") && text.contains("A &amp; B") && text.contains("x&lt;y"))
        #expect(text.contains("<f>SUM(D1:D2)</f><v>5</v>"))
    }
}

private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }
private func day(_ key: String, _ d: Int) -> Date { MonthKey.startDate(key).addingTimeInterval(Double(d - 1) * 86400 + 3600) }

private func sampleInput() -> ExportInput {
    func ex(_ key: String, _ d: Int, _ m: String, _ cat: Category, _ a: String, cur: String = "EUR", fixed: Bool = false, orig: String? = nil) -> ExportExpense {
        ExportExpense(date: day(key, d), createdAt: day(key, d), merchant: m, category: cat.rawValue, amount: dec(a),
                      currency: cur, isFixed: fixed, originalAmount: orig.map(dec))
    }
    var expenses = TestFixtures.fixedTemplate.map { ex("2026-12", 1, $0.0, .fixed, $0.1, fixed: true) }
    expenses += [
        ex("2026-12", 9, "Later shop", .groceries, "100"),
        ex("2026-12", 3, "REWE", .groceries, "50"),
        ex("2026-12", 4, "REWE refund", .groceries, "-20"),
        ex("2026-12", 5, "Kino", .leisure, "12.50"),
        ex("2026-12", 6, "US Shop", .household, "30", cur: "USD", orig: "30"),
        ex("2026-11", 7, "Old", .groceries, "10"),
    ]
    return ExportInput(
        expenses: expenses,
        income: [ExportIncome(date: day("2026-12", 10), source: "Job", note: "Bonus & co", amount: 50)],
        monthSettings: [:], fixedTemplateOrder: TestFixtures.fixedTemplate.map(\.0),
        firstUseMonth: "2026-11", currentMonth: "2026-12",
        defaultSettings: ExportMonthSettings(income: 1000, groceries: 180, leisure: 60, household: 40))
}

struct WorkbookBuilderTests {
    @Test func sheetNamesOldestFirst() {
        let wb = WorkbookBuilder.build(sampleInput())
        #expect(wb.sheets.map(\.name) == ["November 2026", "December 2026"])
    }

    @Test func futureMonthWithDataGetsSheet() {
        var input = sampleInput()
        input.expenses.append(ExportExpense(date: day("2027-02", 3), createdAt: Date(), merchant: "x", category: "Groceries",
                                            amount: 1, currency: "EUR", isFixed: false, originalAmount: nil))
        #expect(WorkbookBuilder.build(input).sheets.map(\.name) == ["November 2026", "December 2026", "February 2027"])
    }

    @Test func layoutAndFormulas() throws {
        let s = WorkbookBuilder.sheet(for: "2026-12", sampleInput())
        #expect(s.cell(5, 1)?.value == .string("Category") && s.cell(5, 4)?.value == .string("Left"))
        // incomes: rows 15 (monthly) and 16 (extra) -> expenses title 18, header 19, first 20
        guard case .formula(let f1, _)? = s.cell(1, 2)?.value else { Issue.record("B1"); return }
        #expect(f1 == "SUM(D15:D16)")
        // 8 fixed + 4 counted = 12 expense rows: 20...31
        guard case .formula(let f2, _)? = s.cell(2, 2)?.value else { Issue.record("B2"); return }
        #expect(f2 == "SUM(D20:D31)")
        guard case .formula(let f3, _)? = s.cell(3, 2)?.value else { Issue.record("B3"); return }
        #expect(f3 == "B1-B2")
        guard case .formula(let spent, _)? = s.cell(7, 3)?.value else { Issue.record("C7"); return }
        #expect(spent == "SUMIFS($D$20:$D$31,$B$20:$B$31,A7)")
        guard case .formula(let sav, _)? = s.cell(10, 2)?.value else { Issue.record("B10"); return }
        #expect(sav == "B1-B6-B7-B8-B9")
        #expect(s.cell(18, 1)?.value == .string("Expenses"))
        // fixed first, template order
        #expect(s.cell(20, 3)?.value == .string("Rent") && s.cell(20, 2)?.value == .string("Fixed"))
        #expect(s.cell(27, 3)?.value == .string("Liability insurance"))
        // then by date ascending
        #expect(s.cell(28, 3)?.value == .string("REWE"))
        #expect(s.cell(29, 3)?.value == .string("REWE refund"))
        #expect(s.cell(31, 3)?.value == .string("Later shop"))
        #expect(s.cell(31, 4)?.value == .number(100))
    }

    @Test func nonEurOnlyInNotCountedSection() {
        let s = WorkbookBuilder.sheet(for: "2026-12", sampleInput())
        let descriptions = s.cells.keys.sorted().compactMap { r -> (Int, XLSXValue)? in
            guard let v = s.cell(r, 3)?.value else { return nil }
            return (r, v)
        }
        let usRow = descriptions.first { $0.1 == .string("US Shop") }?.0
        #expect(usRow == 35)               // expenses end at 31, blank 32, title 33, header 34
        #expect(s.cell(33, 1)?.value == .string("Not counted – needs review"))
        #expect(descriptions.filter { $0.1 == .string("US Shop") }.count == 1)
        #expect(s.cell(usRow ?? 0, 2)?.value == .string("USD"))
        #expect(s.cell(usRow ?? 0, 4)?.value == .number(30))
        #expect(s.cell(usRow ?? 0, 4)?.style == .plain)
    }

    @MainActor
    @Test func cachedValuesMatchMonthCalculator() {
        let input = sampleInput()
        let key = "2026-12"
        let sheet = WorkbookBuilder.sheet(for: key, input)
        let models = input.expenses.map {
            Expense(date: $0.date, merchant: $0.merchant, merchantNormalized: $0.merchant, amount: $0.amount,
                    currency: $0.currency, category: $0.category, isFixed: $0.isFixed)
        }
        let incomes = input.income.map { IncomeEntry(date: $0.date, source: $0.source, note: $0.note, amount: $0.amount) }
        let settings = MonthSettings(monthKey: key, income: 1000, budgetGroceries: 180, budgetLeisure: 60, budgetHousehold: 40)
        let summary = MonthCalculator.summary(expenses: models, incomeEntries: incomes, settings: settings)

        func cached(_ r: Int, _ c: Int) -> Decimal? {
            switch sheet.cell(r, c)?.value {
            case .formula(_, let v)?: return v
            case .number(let v)?: return v
            default: return nil
            }
        }
        #expect(cached(1, 2) == summary.totalIncome && summary.totalIncome == 1050)
        #expect(cached(2, 2) == summary.totalExpenses)
        #expect(cached(3, 2) == summary.leftOver)
        for (i, row) in summary.rows.enumerated() {
            #expect(cached(6 + i, 2) == row.budget, "budget \(row.category)")
            #expect(cached(6 + i, 3) == row.spent, "spent \(row.category)")
            #expect(cached(6 + i, 4) == row.left, "left \(row.category)")
        }
        #expect(summary.rows[0].budget == dec("692.12"))
        #expect(summary.rows[1].spent == 130)
    }
}

@MainActor
struct ExportServiceTests {
    @Test func writesZipFile() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let suite = UserDefaults(suiteName: "export-\(UUID().uuidString)")!
        let defaults = AppDefaults(store: suite)
        defaults.firstUseMonth = MonthKey.key(for: Date())
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #expect(ExportService.export(context: context, defaults: defaults, directory: dir, store: suite))
        let data = try Data(contentsOf: dir.appendingPathComponent("Expenses.xlsx"))
        #expect(data.prefix(2) == Data("PK".utf8))
        #expect(suite.object(forKey: ExportService.lastDateKey) != nil)
    }
}
