import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import AVFoundation

struct CalorieEntryEditorView: View {
    let editingEntry: CalorieEntry?
    let seedEntry: CalorieEntry?
    let seedFavorite: CalorieFavorite?
    let initialMode: CalorieEditorMode

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query private var favorites: [CalorieFavorite]

    @State private var draft: CalorieDraft
    @State private var images: [CalorieDraftImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var isRecognizing = false
    @State private var recognitionMessage: String?
    @State private var ocrTask: Task<Void, Never>?
    @State private var didLoad = false
    @State private var isFavorite = false
    @State private var showCustomFactPrompt = false
    @State private var customFactName = ""
    @State private var customFactUnit = "g"
    @State private var validationMessage: String?

    init(
        editingEntry: CalorieEntry? = nil,
        seedEntry: CalorieEntry? = nil,
        seedFavorite: CalorieFavorite? = nil,
        initialMode: CalorieEditorMode = .manual
    ) {
        self.editingEntry = editingEntry
        self.seedEntry = seedEntry
        self.seedFavorite = seedFavorite
        self.initialMode = initialMode

        let initialDraft: CalorieDraft
        if let editingEntry {
            initialDraft = CalorieDraft(entry: editingEntry)
        } else if let seedEntry {
            initialDraft = CalorieDraft(duplicating: seedEntry)
        } else if let seedFavorite {
            initialDraft = CalorieDraft(favorite: seedFavorite)
        } else {
            initialDraft = CalorieDraft()
        }
        _draft = State(initialValue: initialDraft)
        _isFavorite = State(initialValue: seedFavorite != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                metadataSection
                basisSection
                factsSection
                amountSection
                timeSection
                saveSection
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(isRecognizing)
                }
            }
            .onAppear { prepareExisting() }
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                let batch = items
                pickerItems = []
                Task { @MainActor in
                    await importPicked(batch)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CalorieCameraPicker(isPresented: $showCamera) { image in
                    appendCameraImage(image)
                }
            }
            .alert("提示", isPresented: Binding(
                get: { validationMessage != nil },
                set: { if !$0 { validationMessage = nil } }
            )) {
                Button("好", role: .cancel) { validationMessage = nil }
            } message: {
                Text(validationMessage ?? "")
            }
            .onDisappear {
                ocrTask?.cancel()
            }
        }
    }

    private var title: String {
        if editingEntry != nil { return "编辑记录" }
        switch initialMode {
        case .photo: return "拍照记录"
        case .duplicate: return "再记一次"
        case .manual: return "记录热量"
        }
    }

    // MARK: Photo section

    private var photoSection: some View {
        Section {
            if !images.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(images) { item in
                            ZStack(alignment: .topTrailing) {
                                CalorieDraftThumbnail(item: item)
                                Button {
                                    removeImage(item)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Color.black.opacity(0.55))
                                }
                                .buttonStyle(.plain)
                                .padding(3)
                                .accessibilityLabel("删除照片")
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            } else if initialMode == .photo {
                HStack(spacing: 10) {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.lumenAccent)
                    Text("拍一张营养成分表，尽量让表格完整、清晰、正面朝上。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }

            HStack(spacing: 10) {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: max(1, 3 - images.count),
                    matching: .images
                ) {
                    Label("从相册选择", systemImage: "photo.on.rectangle.angled")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenAccentSoft))
                        .foregroundStyle(Color.lumenAccent)
                }
                .disabled(images.count >= 3)

                Button {
                    openCamera()
                } label: {
                    Label("拍照", systemImage: "camera.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAccent)
                .disabled(images.count >= 3)
            }

            if isRecognizing {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在识别营养成分表…")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }

            if let recognitionMessage {
                Text(recognitionMessage)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !draft.ocrText.isEmpty {
                DisclosureGroup("查看 OCR 原文") {
                    Text(draft.ocrText)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .textSelection(.enabled)
                }
            }

            Text("最多 3 张：营养表必选，正面品名、配料、厂家可选。照片仅保存在本机。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        } header: {
            Text("照片识别")
        }
    }

    // MARK: Metadata

    private var metadataSection: some View {
        Section {
            TextField("食品名称", text: $draft.foodName)
            TextField("品牌", text: $draft.brand)
            TextField("厂家 / 生产商", text: $draft.manufacturer)
            TextField("配料表", text: $draft.ingredients, axis: .vertical)
                .lineLimit(2...6)
            TextField("备注", text: $draft.notes, axis: .vertical)
                .lineLimit(1...4)
            Toggle("收藏这个食物", isOn: $isFavorite)
        } header: {
            Text("基础信息")
        } footer: {
            Text("如果照片里带“产品名称 / 配料表 / 生产商 / 净含量”等，会自动填入；所有字段都可以手动修改。")
        }
    }

    // MARK: Basis

    private var basisSection: some View {
        Section {
            Picker("营养表基准", selection: $draft.basis) {
                ForEach(CalorieLabelBasis.allCases) { basis in
                    Text(basis.title).tag(basis)
                }
            }

            if draft.basis == .perServing || draft.amountUnit == .serving {
                HStack(spacing: 8) {
                    Text("每份为")
                    TextField("0", value: $draft.servingSizeAmount, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Picker("单位", selection: $draft.servingSizeUnit) {
                        Text("g").tag(CalorieAmountUnit.gram)
                        Text("mL").tag(CalorieAmountUnit.milliliter)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }

            if draft.basis == .perPackage || draft.amountUnit == .package {
                HStack(spacing: 8) {
                    Text("每包净含量")
                    TextField("0", value: $draft.packageSizeAmount, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Picker("单位", selection: $draft.packageSizeUnit) {
                        Text("g").tag(CalorieAmountUnit.gram)
                        Text("mL").tag(CalorieAmountUnit.milliliter)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }
        } header: {
            Text("营养表基准")
        } footer: {
            Text("看清表头：每100g、每100mL、每份（需要每份克数）还是每包。基准不同，换算结果完全不同。")
        }
    }

    // MARK: Facts

    private var factsSection: some View {
        Section {
            HStack(spacing: 6) {
                Text("项目")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("数值")
                    .frame(width: 64, alignment: .trailing)
                Text("单位")
                    .frame(width: 38, alignment: .center)
                Text("NRV%")
                    .frame(width: 42, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.lumenInkTertiary)

            ForEach(draft.facts) { fact in
                CalorieFactEditorRow(fact: Binding(
                    get: {
                        draft.facts.first(where: { $0.id == fact.id }) ?? fact
                    },
                    set: { newValue in
                        if let index = draft.facts.firstIndex(where: { $0.id == fact.id }) {
                            draft.facts[index] = newValue
                        }
                    }
                ))
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            draft.facts.removeAll { $0.id == fact.id }
                        } label: {
                            Label("删除项目", systemImage: "trash")
                        }
                    }
            }

            Menu {
                ForEach(missingDefinitions) { definition in
                    Button(definition.name) {
                        appendFact(key: definition.key)
                    }
                }
                Divider()
                Button("自定义项目") {
                    showCustomFactPrompt = true
                    customFactName = ""
                    customFactUnit = "g"
                }
            } label: {
                Label("添加营养项目", systemImage: "plus.circle")
                    .font(.subheadline.weight(.semibold))
            }

            if showCustomFactPrompt {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("项目名称", text: $customFactName)
                        TextField("单位", text: $customFactUnit)
                            .frame(width: 54)
                    }
                    HStack(spacing: 12) {
                        Button("添加") {
                            addCustomFact()
                        }
                        .disabled(customFactName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("取消") {
                            showCustomFactPrompt = false
                        }
                        .foregroundStyle(Color.lumenInkSecondary)
                        Spacer()
                    }
                    .font(.caption.weight(.semibold))
                }
            }

            energySummary
        } header: {
            Text("营养成分 · \(draft.basisDescription)")
        } footer: {
            Text("识别结果可以逐项修改；数值按标签原始基准填写，单位请与标签一致（如 kJ、kcal、g、mg、μg）。")
        }
    }

    private var energySummary: some View {
        let result = draft.referenceEnergy
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("当前基准能量")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(CalorieFormat.kcal(result.kcal))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.lumenAccent)
            }
            Text("\(draft.basisDescription) · \(result.source.title)")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)

            if result.mismatch, let label = result.labelKcal, let macro = result.macroKcal {
                Text("标签能量 \(CalorieFormat.kcal(label)) 与宏量计算 \(CalorieFormat.kcal(macro)) 相差超过 20%，请核对。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenCoral)
                    .fixedSize(horizontal: false, vertical: true)
                Button("按宏量营养素重算能量") {
                    recalculateEnergyFromMacros()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
                .buttonStyle(.plain)
            } else if result.labelKcal == nil, let macro = result.macroKcal {
                Text("没有填写能量，当前按宏量营养素计算为 \(CalorieFormat.kcal(macro))")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenAmber)
                    .fixedSize(horizontal: false, vertical: true)
                Button("写入能量项目") {
                    recalculateEnergyFromMacros()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
    }

    private var missingDefinitions: [CalorieNutrientDefinition] {
        let existing = Set(draft.facts.map(\.key))
        return CalorieNutrientCatalog.definitions.filter { !existing.contains($0.key) }
    }

    // MARK: Amount

    private var amountSection: some View {
        Section {
            HStack(spacing: 8) {
                Text("我吃了")
                TextField("100", value: $draft.amount, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                Picker("单位", selection: $draft.amountUnit) {
                    ForEach(CalorieAmountUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            HStack(spacing: 8) {
                Text("液体密度")
                TextField("可选", value: $draft.density, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                Text("g/mL")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkTertiary)
            }

            conversionPreview
        } header: {
            Text("本份食用量")
        } footer: {
            Text("标签按每份/每包但没写克数时，需要先在上方填写每份/每包克数；克与毫升混用时如果没有密度，会按 1 g ≈ 1 mL 估算并提示。")
        }
    }

    @ViewBuilder
    private var conversionPreview: some View {
        let conversion = draft.conversion
        if let factor = conversion.factor {
            HStack {
                Text("换算系数")
                    .font(.subheadline)
                Spacer()
                Text("× \(CalorieFormat.number(factor, maximumFractionDigits: 4))")
                    .font(.subheadline.monospacedDigit())
            }
            if let note = conversion.note {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenAmber)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("本次摄入")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(CalorieFormat.kcal(draft.totalEnergy.kcal))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color.lumenAccent)
            }
            if draft.totalEnergy.kcal <= 0 {
                Text("还没有能量数据：请填写能量，或填写蛋白质 / 脂肪 / 碳水化合物后按宏量计算。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenAmber)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !draft.scaledFacts.isEmpty {
                Text("本次食用量换算后的成分")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.lumenInkTertiary)
                    .padding(.top, 2)
                ForEach(draft.scaledFacts) { fact in
                    HStack(spacing: 8) {
                        Text(fact.name)
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(1)
                        Spacer()
                        Text(CalorieFormat.nutrient(fact.value, unit: fact.unit))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Color.lumenInk)
                    }
                }
            }
        } else if let error = conversion.error {
            Text(error)
                .font(.caption)
                .foregroundStyle(Color.lumenCoral)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Time & save

    private var timeSection: some View {
        Section {
            Picker("类型", selection: $draft.mealType) {
                ForEach(CalorieMealType.allCases) { meal in
                    Label(meal.title, systemImage: meal.symbol).tag(meal)
                }
            }
            DatePicker("进食时间", selection: $draft.eatenAt, displayedComponents: [.date, .hourAndMinute])
        } header: {
            Text("时间与类型")
        }
    }

    private var saveSection: some View {
        Section {
            Button {
                save()
            } label: {
                Label("保存记录", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(isRecognizing)
            Text("数据仅供参考，不构成医疗建议。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
    }

    // MARK: Image handling

    private func prepareExisting() {
        guard !didLoad else { return }
        didLoad = true
        guard let editingEntry else { return }

        images = editingEntry.imageFileNames.compactMap { name in
            let path = LumenFiles.caloriePhotoURL(name).path
            guard let image = UIImage(contentsOfFile: path) else { return nil }
            return CalorieDraftImage(image: image, fileName: name)
        }
        let original = editingEntry.foodName.lowercased()
        if favorites.contains(where: { $0.name.lowercased() == original }) {
            isFavorite = true
        }
    }

    private func openCamera() {
        guard images.count < 3 else {
            validationMessage = "最多添加 3 张照片"
            return
        }
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            validationMessage = "此设备没有可用相机，请从相册选择照片"
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showCamera = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted {
                        showCamera = true
                    } else {
                        validationMessage = "没有相机权限，请在系统设置中允许 Lumen 使用相机"
                    }
                }
            }
        default:
            validationMessage = "没有相机权限，请在系统设置中允许 Lumen 使用相机"
        }
    }

    private func appendCameraImage(_ image: UIImage) {
        guard images.count < 3 else {
            validationMessage = "最多添加 3 张照片"
            return
        }
        images.append(CalorieDraftImage(image: image.calorieNormalized(), fileName: nil))
        recognizeCurrentImages()
    }

    @MainActor
    private func importPicked(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard images.count < 3 else {
                validationMessage = "最多添加 3 张照片"
                break
            }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data)?.calorieNormalized() {
                images.append(CalorieDraftImage(image: image, fileName: nil))
            }
        }
        recognizeCurrentImages()
    }

    private func removeImage(_ item: CalorieDraftImage) {
        images.removeAll { $0.id == item.id }
        if images.isEmpty {
            recognitionMessage = nil
        }
    }

    private func recognizeCurrentImages() {
        ocrTask?.cancel()
        let snapshot = images
        guard !snapshot.isEmpty else {
            isRecognizing = false
            recognitionMessage = nil
            return
        }

        isRecognizing = true
        recognitionMessage = nil
        ocrTask = Task { @MainActor in
            var results: [CalorieLabelParse] = []
            var texts: [String] = []
            for item in snapshot {
                if Task.isCancelled { return }
                guard let image = item.image else { continue }
                if let lines = try? await OCRService.recognizeLines(in: image) {
                    let parsed = CalorieLabelParser.parse(lines: lines)
                    results.append(parsed)
                    texts.append(parsed.rawText)
                }
            }
            if Task.isCancelled { return }
            isRecognizing = false
            applyRecognition(results: results, texts: texts)
        }
    }

    private func applyRecognition(results: [CalorieLabelParse], texts: [String]) {
        guard !results.isEmpty else {
            recognitionMessage = "没有识别到文字，请重试或手动填写"
            return
        }

        let sorted = results.sorted { $0.score > $1.score }
        var appliedFacts = false

        if let bestFacts = sorted.first(where: { !$0.facts.isEmpty }) {
            draft.facts = bestFacts.facts
            appliedFacts = true
        }
        if let basis = sorted.compactMap(\.basis).first {
            draft.basis = basis
        }
        if let serving = sorted.compactMap(\.servingSize).first {
            draft.servingSizeAmount = serving.amount
            draft.servingSizeUnit = serving.unit
        }
        if let package = sorted.compactMap(\.packageSize).first {
            draft.packageSizeAmount = package.amount
            draft.packageSizeUnit = package.unit
        }

        if draft.foodName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let name = sorted.compactMap(\.foodName).first {
            draft.foodName = name
        }
        if draft.brand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let brand = sorted.compactMap(\.brand).first {
            draft.brand = brand
        }
        if draft.manufacturer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let manufacturer = sorted.compactMap(\.manufacturer).first {
            draft.manufacturer = manufacturer
        }
        if draft.ingredients.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let ingredients = sorted.compactMap(\.ingredients).first {
            draft.ingredients = ingredients
        }

        if !texts.isEmpty {
            draft.ocrText = texts.joined(separator: "\n\n")
        }
        draft.source = .photo

        if draft.amountUnit == .gram, draft.amount == 100 {
            switch draft.basis {
            case .per100g:
                break
            case .per100ml:
                draft.amountUnit = .milliliter
            case .perServing:
                draft.amount = 1
                draft.amountUnit = .serving
            case .perPackage:
                draft.amount = 1
                draft.amountUnit = .package
            }
        }

        let decodedCount = draft.facts.count
        var pieces: [String] = []
        if appliedFacts {
            pieces.append("已识别 \(decodedCount) 项营养成分，请核对后保存")
        } else if decodedCount > 0 {
            pieces.append("没有识别到新的营养成分表，已保留当前数据")
        } else {
            pieces.append("没有识别到营养成分表，请手动填写或重新拍照")
        }
        if let name = sorted.compactMap(\.foodName).first, !name.isEmpty {
            pieces.append("已尝试填入品名")
        }
        if let ingredients = sorted.compactMap(\.ingredients).first, !ingredients.isEmpty {
            pieces.append("已尝试填入配料")
        }
        let warnings = Array(sorted.flatMap(\.warnings).prefix(2))
        pieces.append(contentsOf: warnings)
        recognitionMessage = pieces.joined(separator: "；")
    }

    // MARK: Fact operations

    private func appendFact(key: String) {
        guard let fact = CalorieNutrientCatalog.fact(key: key) else { return }
        guard !draft.facts.contains(where: { $0.key == fact.key }) else { return }
        draft.facts.append(fact)
    }

    private func addCustomFact() {
        let name = customFactName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let unit = customFactUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.facts.append(CalorieNutrient(
            key: "custom-\(UUID().uuidString)",
            name: name,
            value: 0,
            unit: unit.isEmpty ? "g" : unit,
            nrvPercent: 0
        ))
        showCustomFactPrompt = false
        customFactName = ""
        customFactUnit = "g"
    }

    private func recalculateEnergyFromMacros() {
        guard let macroKcal = CalorieMath.macroEnergyKcal(from: draft.facts) else {
            validationMessage = "蛋白质 / 脂肪 / 碳水化合物不足，无法按宏量营养素计算能量"
            return
        }
        if let index = draft.facts.firstIndex(where: { $0.key == "energy" }) {
            let unit = draft.facts[index].unit.lowercased()
            if unit == "kcal" || unit == "千卡" || unit == "大卡" {
                draft.facts[index].value = macroKcal
            } else {
                draft.facts[index].value = macroKcal * CalorieMath.kjPerKcal
                draft.facts[index].unit = "kJ"
            }
        } else {
            draft.facts.insert(
                CalorieNutrient(
                    key: "energy",
                    name: "能量",
                    value: macroKcal * CalorieMath.kjPerKcal,
                    unit: "kJ"
                ),
                at: 0
            )
        }
    }

    // MARK: Save

    private func save() {
        let name = draft.foodName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            validationMessage = "请填写食品名称"
            return
        }
        guard draft.amount > 0 else {
            validationMessage = "请填写本份食用量"
            return
        }
        guard draft.facts.allSatisfy({ $0.value >= 0 && $0.nrvPercent >= 0 }) else {
            validationMessage = "营养数值和 NRV% 不能为负数"
            return
        }
        let conversion = draft.conversion
        guard let factor = conversion.factor, conversion.error == nil else {
            validationMessage = conversion.error ?? "无法换算本份食用量，请检查营养表基准和每份/每包克数"
            return
        }
        let scaled = CalorieMath.scaled(draft.facts, factor: factor)
        guard CalorieMath.hasUsableEnergy(scaled) else {
            validationMessage = "请填写能量，或填写足够的蛋白质 / 脂肪 / 碳水化合物"
            return
        }

        var finalImageNames: [String] = []
        for item in images {
            if let fileName = item.fileName {
                finalImageNames.append(fileName)
            } else if let image = item.image, let saved = LumenFiles.saveCalorieImage(image) {
                finalImageNames.append(saved)
            }
        }
        draft.source = finalImageNames.isEmpty ? .manual : .photo

        let oldImageNames = editingEntry?.imageFileNames ?? []
        let oldName: String? = {
            if let editingEntry { return editingEntry.foodName }
            if let seedFavorite { return seedFavorite.name }
            return nil
        }()
        if let editingEntry {
            editingEntry.apply(draft, factor: factor, imageNames: finalImageNames)
        } else {
            let entry = CalorieEntry.make(from: draft, factor: factor, imageNames: finalImageNames)
            context.insert(entry)
        }

        upsertFavorite(name: name, oldName: oldName)

        try? context.save()

        for old in oldImageNames where !finalImageNames.contains(old) {
            LumenFiles.deleteCalorieImage(named: old)
        }
        dismiss()
        toast.show("已保存")
    }

    private func upsertFavorite(name: String, oldName: String?) {
        let normalized = name.lowercased()
        let oldNormalized = oldName?.lowercased()

        if isFavorite {
            if let existing = favorites.first(where: { $0.name.lowercased() == normalized }) {
                existing.apply(draft)
            } else if let oldNormalized,
                      oldNormalized != normalized,
                      let existing = favorites.first(where: { $0.name.lowercased() == oldNormalized }) {
                existing.apply(draft)
            } else {
                let favorite = CalorieFavorite(
                    name: name,
                    brand: draft.brand,
                    manufacturer: draft.manufacturer,
                    ingredients: draft.ingredients,
                    basis: draft.basis,
                    servingSizeAmount: draft.servingSizeAmount,
                    servingSizeUnit: draft.servingSizeUnit,
                    packageSizeAmount: draft.packageSizeAmount,
                    packageSizeUnit: draft.packageSizeUnit,
                    density: draft.density,
                    facts: draft.facts
                )
                context.insert(favorite)
            }
        } else {
            if let oldNormalized {
                for favorite in favorites {
                    if favorite.name.lowercased() == oldNormalized {
                        context.delete(favorite)
                    }
                }
            }
        }
    }
}

// MARK: - Draft image

private struct CalorieDraftImage: Identifiable {
    let id = UUID()
    var image: UIImage?
    var fileName: String?
}

private struct CalorieDraftThumbnail: View {
    let item: CalorieDraftImage

    var body: some View {
        Group {
            if let image = item.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let name = item.fileName {
                CaloriePhotoThumbnail(fileNames: [name], size: 74, cornerRadius: 16)
            } else {
                ZStack {
                    Color.lumenSurfaceAlt
                    Image(systemName: "photo")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
        }
        .frame(width: 74, height: 74)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }
}

// MARK: - Fact row

private struct CalorieFactEditorRow: View {
    @Binding var fact: CalorieNutrient

    var body: some View {
        HStack(spacing: 6) {
            Text(fact.name)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(1)

            TextField("0", value: $fact.value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 64)
                .textFieldStyle(.roundedBorder)
                .font(.subheadline)

            TextField("单位", text: $fact.unit)
                .textInputAutocapitalization(.never)
                .multilineTextAlignment(.center)
                .frame(width: 38)
                .textFieldStyle(.roundedBorder)
                .font(.caption)

            TextField("0", value: $fact.nrvPercent, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 42)
                .textFieldStyle(.roundedBorder)
                .font(.caption)
        }
    }
}

// MARK: - Camera picker

struct CalorieCameraPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onImage: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CalorieCameraPicker

        init(_ parent: CalorieCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.isPresented = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.isPresented = false
        }
    }
}
