import SwiftUI
import Foundation
import SwiftData

// MARK: - Ledger

enum LedgerCategory {
    static let expense = ["餐饮", "交通", "学习", "娱乐", "购物", "住房", "医疗", "其他"]
    static let income = ["生活费", "奖学金", "兼职", "其他"]
}

private let ledgerMonthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy-MM"
    return formatter
}()

private func ledgerMonthLabel(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy 年 M 月"
    return formatter.string(from: date)
}

struct LedgerView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query private var budgets: [LedgerBudget]

    @State private var month = Date()
    @State private var showEntryEditor = false
    @State private var editingEntry: LedgerEntry?
    @State private var showBudgetEditor = false

    private var monthKey: String { ledgerMonthFormatter.string(from: month) }

    private var monthEntries: [LedgerEntry] {
        let calendar = Calendar.current
        return entries.filter {
            calendar.isDate($0.date, equalTo: month, toGranularity: .month)
        }
    }

    private var budget: LedgerBudget? {
        budgets.first { $0.monthKey == monthKey }
    }

    private var spent: Double {
        monthEntries.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount }
    }

    private var income: Double {
        monthEntries.filter(\.isIncome).reduce(0) { $0 + $1.amount }
    }

    private var remaining: Double? {
        guard let budget else { return nil }
        return budget.amount - spent
    }

    private var expenseByCategory: [(String, Double)] {
        Dictionary(grouping: monthEntries.filter { !$0.isIncome }, by: \.category)
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.1 > $1.1 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                monthPicker
                overviewCard
                categoryCard

                HStack {
                    Text("本月账目")
                        .font(.headline)
                    Spacer()
                    Button {
                        editingEntry = nil
                        showEntryEditor = true
                    } label: {
                        Label("记一笔", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                    }
                }

                if monthEntries.isEmpty {
                    LumenEmptyState(
                        title: "本月还没有账目",
                        message: "记录每一笔支出，月底才知道钱花在了哪里。",
                        systemImage: "yensign.circle",
                        actionTitle: "记第一笔"
                    ) {
                        editingEntry = nil
                        showEntryEditor = true
                    }
                    .lumenCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(monthEntries) { entry in
                            HStack(spacing: 4) {
                                Button {
                                    editingEntry = entry
                                    showEntryEditor = true
                                } label: {
                                    LedgerRow(entry: entry)
                                }
                                .buttonStyle(.plain)

                                Button(role: .destructive) {
                                    delete(entry)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.footnote)
                                        .foregroundStyle(Color.lumenCoral)
                                        .frame(width: 34, height: 34)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("删除账目")
                            }
                            if entry.id != monthEntries.last?.id { LumenHairline() }
                        }
                    }
                    .lumenCard(padding: LumenSpacing.md)
                }

                Text("账本默认仅保存在本机；你可以在设置中单独决定是否允许 GPA 与账本云同步。统计结果仅供参考，不构成财务建议。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("Lumen 账本")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEntryEditor) {
            LedgerEntryEditor(entry: editingEntry) { title, amount, isIncome, category, note, date, paymentMethod, tags in
                saveEntry(
                    title: title,
                    amount: amount,
                    isIncome: isIncome,
                    category: category,
                    note: note,
                    date: date,
                    paymentMethod: paymentMethod,
                    tags: tags
                )
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showBudgetEditor) {
            LedgerBudgetEditor(current: budget?.amount ?? 0) { amount in
                saveBudget(amount)
            }
            .presentationDetents([.height(260)])
        }
    }

    private var monthPicker: some View {
        HStack {
            Button {
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(ledgerMonthLabel(month))
                .font(.headline)
            Spacer()
            Button {
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.lumenAccent)
        .padding(.vertical, 4)
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("本月结余")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text(String(format: "¥ %.2f", remaining ?? (income - spent)))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle((remaining ?? 0) < 0 ? Color.lumenCoral : Color.lumenInk)
                }
                Spacer()
                Button {
                    showBudgetEditor = true
                } label: {
                    Label("预算", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.lumenAccentSoft))
                        .foregroundStyle(Color.lumenAccent)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: LumenSpacing.lg) {
                metric("支出", spent, color: .lumenCoral)
                metric("收入", income, color: .lumenMint)
                metric("预算", budget?.amount ?? 0, color: .lumenAccent)
            }

            if let budget, budget.amount > 0 {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.lumenSurfaceAlt)
                        Capsule()
                            .fill(spent > budget.amount ? Color.lumenCoral : Color.lumenAccent)
                            .frame(width: proxy.size.width * min(spent / budget.amount, 1))
                    }
                }
                .frame(height: 8)
            }
        }
        .lumenCard()
    }

    private func metric(_ title: String, _ value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
            Text(String(format: "¥%.0f", value))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)
        }
    }

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("支出构成")
                .font(.headline)
            if expenseByCategory.isEmpty {
                Text("记几笔支出后，这里会显示分类占比。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            } else {
                ForEach(expenseByCategory.prefix(5).indices, id: \.self) { index in
                    HStack {
                        Text(expenseByCategory[index].0)
                            .font(.subheadline)
                        Spacer()
                        Text(String(format: "¥%.2f", expenseByCategory[index].1))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                }
            }
        }
        .lumenCard()
    }

    private func shiftMonth(_ value: Int) {
        month = Calendar.current.date(byAdding: .month, value: value, to: month) ?? month
    }

    private func delete(_ entry: LedgerEntry) {
        context.delete(entry)
        try? context.save()
        toast.show("账目已删除")
    }

    private func saveEntry(
        title: String,
        amount: Double,
        isIncome: Bool,
        category: String,
        note: String,
        date: Date,
        paymentMethod: String,
        tags: String
    ) {
        if let entry = editingEntry {
            entry.title = title
            entry.amount = amount
            entry.isIncome = isIncome
            entry.category = category
            entry.note = note
            entry.date = date
            entry.paymentMethod = paymentMethod
            entry.tags = tags
            entry.updatedAt = .now
        } else {
            context.insert(
                LedgerEntry(
                    title: title,
                    amount: amount,
                    isIncome: isIncome,
                    category: category,
                    note: note,
                    date: date,
                    paymentMethod: paymentMethod,
                    tags: tags
                )
            )
        }
        try? context.save()
        showEntryEditor = false
        toast.show("账目已保存")
    }

    private func saveBudget(_ amount: Double) {
        if let budget {
            budget.amount = amount
            budget.updatedAt = .now
        } else {
            context.insert(LedgerBudget(monthKey: monthKey, amount: amount))
        }
        try? context.save()
        showBudgetEditor = false
        toast.show("预算已更新")
    }
}

private struct LedgerRow: View {
    let entry: LedgerEntry

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: entry.isIncome ? "arrow.down.left" : "arrow.up.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(entry.isIncome ? Color.lumenMint : Color.lumenCoral)
                .frame(width: 30, height: 30)
                .background(Circle().fill((entry.isIncome ? Color.lumenMint : Color.lumenCoral).opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lumenInk)
                Text("\(entry.category) · \(entry.paymentMethod) · \(entry.date.formatted(date: .abbreviated, time: .omitted))\(entry.tags.isEmpty ? "" : " · \(entry.tags)")\(entry.note.isEmpty ? "" : " · \(entry.note)")")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text("\(entry.isIncome ? "+" : "-")¥\(String(format: "%.2f", entry.amount))")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(entry.isIncome ? Color.lumenMint : Color.lumenCoral)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

private struct LedgerEntryEditor: View {
    let entry: LedgerEntry?
    let onSave: (String, Double, Bool, String, String, Date, String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var amount = ""
    @State private var isIncome = false
    @State private var category = "餐饮"
    @State private var note = ""
    @State private var date = Date()
    @State private var paymentMethod = "微信"
    @State private var tags = ""
    @State private var error: String?

    private var categories: [String] { isIncome ? LedgerCategory.income : LedgerCategory.expense }
    private let paymentMethods = ["微信", "支付宝", "银行卡", "现金", "其他"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("类型", selection: $isIncome) {
                        Text("支出").tag(false)
                        Text("收入").tag(true)
                    }
                    .pickerStyle(.segmented)
                    TextField("名称", text: $title)
                    TextField("金额", text: $amount).keyboardType(.decimalPad)
                    Picker("分类", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("支付方式", selection: $paymentMethod) {
                        ForEach(paymentMethods, id: \.self) { Text($0).tag($0) }
                    }
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("标签（逗号分隔，可选）", text: $tags)
                    TextField("备注（可选）", text: $note)
                } footer: {
                    if let error { Text(error).foregroundStyle(Color.lumenCoral) }
                }
            }
            .navigationTitle(entry == nil ? "记一笔" : "编辑账目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { submit() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let entry else { return }
                title = entry.title
                amount = String(entry.amount)
                isIncome = entry.isIncome
                category = entry.category
                note = entry.note
                date = entry.date
                paymentMethod = entry.paymentMethod
                tags = entry.tags
            }
            .onChange(of: isIncome) { _, _ in
                if !categories.contains(category) { category = categories[0] }
            }
        }
    }

    private func submit() {
        guard let value = Double(amount), value > 0 else {
            error = "请输入大于 0 的金额"
            return
        }
        onSave(
            title.trimmingCharacters(in: .whitespaces),
            value,
            isIncome,
            category,
            note.trimmingCharacters(in: .whitespaces),
            date,
            paymentMethod,
            tags.trimmingCharacters(in: .whitespaces)
        )
        dismiss()
    }
}

private struct LedgerBudgetEditor: View {
    let current: Double
    let onSave: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("本月预算", text: $amount).keyboardType(.decimalPad)
                } footer: {
                    Text("预算只保存在本机，用于计算本月结余和超支提醒。")
                }
            }
            .navigationTitle("设置预算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard let value = Double(amount), value >= 0 else { return }
                        onSave(value)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if current > 0 { amount = String(current) }
            }
        }
    }
}
