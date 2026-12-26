import SwiftUI
import PDFKit

struct ReaderView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.sizeCategory) private var textSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalClass
    @StateObject private var reader: ReaderModel
    @State private var lease = UUID()
    @State private var reconnect = false
    @State private var slider: Double?
    @State private var brightness: CGFloat?
    @State private var writtenLight: CGFloat?
    /// Decided when the book opens: the first page may be counted as read while the reader still looks at the explanation.
    @State private var newcomer = false
    @State private var share: ShareItem?

    init(request: ReadingRequest) {
        _reader = StateObject(wrappedValue: ReaderModel(request))
    }

    private var book: Book { reader.book }
    private var paper: ReadingPaper { store.paper }
    private var colors: PaperStyle { paper.style }
    private var compact: Bool { verticalClass == .compact || typeSize.isAccessibilitySize }
    /// Someone who has never read here is shown once how a page turns and where the tools are.
    private var firstLook: Bool {
        newcomer && reader.ready && paper.mode == 0 && !book.pdf && !store.data.flag("met")
    }
    private var quiet: Bool { !reader.chrome && !reader.automatic && reader.trail == nil }

    var body: some View {
        ZStack {
            Color(rgb: colors.background).ignoresSafeArea()
            VStack(spacing: 0) {
                surface.frame(maxWidth: book.pdf ? .infinity : 800, maxHeight: .infinity)
                // Keep the text container the same size when the controls come and go.
                if reader.ready {
                    quietFooter
                        .frame(height: compact ? 35 : 39)
                        .opacity(quiet ? 1 : 0)
                        .allowsHitTesting(quiet)
                        .accessibilityHidden(!quiet)
                }
            }
            .overlay {
                if paper.warmth > 0 {
                    Color(rgb: 0xFF9123).opacity(Double(paper.warmth) * 0.0023)
                        .ignoresSafeArea().allowsHitTesting(false)
                }
            }
            if paper.ruler && reader.ready && !reader.chrome {
                FocusRuler(position: $reader.rulerPosition, height: CGFloat(paper.pointSize) * CGFloat(paper.tall) * 0.27)
            }
            if reader.sleeping {
                Button { reader.touch() } label: {
                    Label("توقّف حساب الوقت، المس للمتابعة", systemImage: "pause.circle")
                        .font(.waqti(14, bold: true)).foregroundColor(.white)
                        .padding(.horizontal, 18).padding(.vertical, 13).background(Ink.deep.opacity(0.88), in: Capsule())
                }.buttonStyle(.plain)
            }
            VStack(spacing: 0) {
                if reader.chrome || !reader.ready { header.transition(.move(edge: .top).combined(with: .opacity)) }
                Spacer(minLength: 0)
                if reader.ready {
                    if reader.automatic { automaticControls }
                    else if reader.chrome { toolbar.transition(.move(edge: .bottom).combined(with: .opacity)) }
                    else if let trail = reader.trail { searchControls(trail) }
                    else { floatingButtons }
                }
            }
        }
        .overlay {
            if firstLook {
                FirstLook {
                    store.set("met", true)
                    reader.chrome = false
                }
            }
        }
        .overlay(alignment: reader.pickLow ? .top : .bottom) {
            if let selection = reader.picked, reader.panel == nil {
                PickBar(reader: reader, selection: selection) { share = $0 }
                    .padding(.vertical, 10).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.14), value: reader.picked?.id)
        .background(Color.clear.sheet(item: $share) { ActivitySheet(item: $0) })
        .accessibilityAction(.escape) { if reader.picked != nil { reader.dropPick() } else { exit() } }
        .statusBarHidden(!reader.chrome && reader.ready)
        .task(id: !reader.chrome && reader.ready) { SkyStatusBar.shared.concealed = !reader.chrome && reader.ready }
        .onDisappear { SkyStatusBar.shared.concealed = false }
        .persistentSystemOverlays(reader.chrome ? .automatic : .hidden)
        .preferredColorScheme(colors.dark ? .dark : .light)
        .sheet(item: $reader.panel, onDismiss: { reader.touch() }) { panel in
            panelContent(panel).presentationDetents([.medium, .large])
        }
        .modifier(ReconnectFile(book: book, choosing: $reconnect) {
            Task { await reader.prepare(store) }
        })
        .onAppear {
            if !store.data.flag("met") { newcomer = newcomer || (store.isPreview ? store.data.flag("showFirstLook") : store.totals.pages == 0) }
            if newcomer { reader.chrome = false }
            reader.enter(store)
            reader.active = phase == .active
            updateScreen()
        }
        .onDisappear {
            reader.leave(store)
            ScreenLease.set(lease, active: false)
            restoreLight()
        }
        .onChange(of: phase) { next in
            reader.active = next == .active
            if next == .active { reader.touch() }
            else { reader.save(store); store.flush(); reader.automatic = false }
            updateScreen()
        }
        .onChange(of: store.focusVisible) { covered in
            guard reader.visible else { return }
            if covered {
                reader.automatic = false
                reader.save(store)
            } else {
                if store.clock.isRunning { store.clock.pause() }
                reader.touch()
            }
            updateScreen()
        }
        .onChange(of: reader.sleeping) { _ in updateScreen() }
        .onChange(of: paper) { new in
            reader.setStyle(new, store: store)
            updateScreen()
        }
        .onChange(of: reader.panel?.id) { id in if id != nil { reader.automatic = false; reader.touch() } }
        .task { await reader.prepare(store) }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                reader.tick(store)
            }
        }
    }

    @ViewBuilder private var surface: some View {
        if reader.needsFile {
            GeometryReader { size in
                ScrollView {
                    VStack(spacing: 14) {
                        Cover(book: book, width: compact ? 74 : 108)
                        Text("اختر الملف الأصلي لاستعادة موضعك ومقتطفاتك على هذا الجهاز.")
                            .font(.waqti(16)).foregroundColor(Color(rgb: colors.ink)).multilineTextAlignment(.center)
                        ActionButton("اختر الملف", "doc") { reconnect = true }
                    }.padding(24).padding(.top, 66).readingWidth(500)
                        .frame(minHeight: size.size.height)
                }
            }
        } else if !reader.error.isEmpty {
            VStack(spacing: 15) {
                Retry(text: reader.error) { reader.retry(store) }
                if reader.count > 0 {
                    ActionButton("انتقل إلى صفحة أخرى", "list.number", tint: .secondary) { reader.panel = .navigate }
                }
            }.padding(22).readingWidth(520)
        } else if !reader.ready && reader.count > 0 && !book.pdf && !reader.preparing {
            PageOnItsWay(color: Color(rgb: colors.ink))
        } else if !reader.ready {
            VStack(spacing: 22) {
                Cover(book: book, width: 138)
                Loading("نفتح كتابك…")
            }
        } else if let document = reader.document {
            PDFBook(model: reader, store: store, document: document, target: reader.page, jump: reader.jump,
                    zoom: paper.pdfMode == 1, mark: reader.citation, highlights: bookQuotes, match: reader.trail?.current)
                .id(paper.pdfMode).modifier(PDFNight(enabled: colors.dark))
        } else {
            GeometryReader { viewport in
                let settings = TextSettings(paper: paper, title: book.shortTitle, author: book.author, quotes: bookQuotes,
                                            mark: reader.citation, match: reader.trail?.current, category: category)
                if paper.mode == 0 {
                    BoundBook(model: reader, store: store, settings: settings, size: viewport.size, window: reader.window,
                              jump: reader.jump, revision: reader.revision, reduced: reduce).id(reduce)
                } else {
                    ScrollingBook(model: reader, store: store, settings: settings, viewport: viewport.size,
                                  window: reader.window, jump: reader.jump,
                                  automatic: reader.automatic && reader.active && reader.panel == nil)
                }
            }
        }
    }

    private var bookQuotes: [ReadingQuote] { store.quotes.filter { $0.book == book.id } }
    private var category: UIContentSizeCategory {
        switch textSize {
        case .extraSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .extraLarge: return .extraLarge
        case .extraExtraLarge: return .extraExtraLarge
        case .extraExtraExtraLarge: return .extraExtraExtraLarge
        case .accessibilityMedium: return .accessibilityMedium
        case .accessibilityLarge: return .accessibilityLarge
        case .accessibilityExtraLarge: return .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge: return .accessibilityExtraExtraLarge
        case .accessibilityExtraExtraExtraLarge: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            RoundButton("arrow.backward", "أغلق الكتاب", tint: .white, fill: .white.opacity(0.13)) { exit() }
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityIdentifier("reader.close")
            VStack(alignment: .leading, spacing: 2) {
                Text(book.shortTitle).font(.titleInk(17)).foregroundColor(.white).lineLimit(1)
                if !compact { Text(book.author).font(.waqti(12)).foregroundColor(.white.opacity(0.77)).lineLimit(1) }
            }
            Spacer(minLength: 0)
            Button { reader.panel = .time } label: {
                HStack(spacing: 5) {
                    Hourglass(kind: store.glass, material: store.readingSand, fraction: store.dailyFraction, running: reader.ready && !reader.sleeping)
                        .frame(width: 20, height: 33).accessibilityHidden(true)
                    Text(clockText(reader.elapsed)).font(.waqti(13, bold: true)).lineLimit(1).minimumScaleFactor(0.6)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 4)
                .background(.white.opacity(0.12), in: Capsule())
            }.buttonStyle(Pressed()).accessibilityLabel("وقت القراءة \(clockText(reader.elapsed))")
            let saved = store.markers(book).contains(reader.page)
            RoundButton(saved ? "bookmark.fill" : "bookmark", saved ? "أزل الفاصل" : "احفظ فاصلًا",
                        tint: saved ? Ink.honey : .white, fill: .white.opacity(0.12), size: 39) {
                store.toggleMark(book, page: reader.page)
                Sensory.shared.tap()
            }.disabled(!reader.ready).accessibilityIdentifier("reader.mark")
        }.padding(.horizontal, 12).padding(.vertical, 8).readingWidth(840)
            .background(Ink.heading.ignoresSafeArea(edges: .top))
    }

    private var quietFooter: some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Button { reader.center() } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 32).contentShape(Rectangle())
                }.accessibilityLabel("أدوات القراءة").accessibilityIdentifier("reader.controls")
                if paper.time && !typeSize.isAccessibilitySize { Text(clockText(reader.elapsed)).environment(\.layoutDirection, .leftToRight) }
                Spacer(minLength: 4)
                Text("\(ar(reader.page + 1)) من \(ar(reader.count))").lineLimit(1)
                Spacer(minLength: 4)
                if store.markers(book).contains(reader.page) { Image(systemName: "bookmark.fill") }
                Button { reader.center() } label: {
                    Text(ar(Int(reader.progress * 100)) + "٪").frame(minWidth: 44)
                }
            }.padding(.horizontal, 12).font(.waqti(12)).foregroundColor(Color(rgb: colors.muted))
            Meter(fraction: reader.progress, height: 2)
        }
    }

    private var toolbar: some View {
        VStack(spacing: 5) {
            if !compact { shortcuts }
            pageBar
            HStack(spacing: 0) {
                tool("الفهرس", "list.bullet") { reader.panel = .navigate }
                tool("بحث", "magnifyingglass") { reader.panel = .search }
                    .accessibilityIdentifier("reader.search")
                tool("اسأل", "questionmark.bubble.fill", gold: true) { reader.panel = .ask }
                tool("المظهر", "textformat.size") { reader.panel = .appearance }
                tool("الدفتر", "square.and.pencil") { reader.panel = .note }
            }
        }
        .padding(.horizontal, 12).padding(.top, compact ? 5 : 12).padding(.bottom, compact ? 2 : 6)
        .readingWidth(760)
        .background(Ink.canvas.ignoresSafeArea(edges: .bottom))
        .clipShape(TopCorners(radius: 23, below: 80)).shadow(color: .black.opacity(0.15), radius: 15, y: -4)
        .onTapGesture { reader.touch() }
    }

    private var shortcuts: some View {
        HStack(spacing: 6) {
            if !book.pdf {
                RoundButton("minus", "تصغير الخط", fill: Ink.canvas, size: 34) {
                    store.set("size", max(15, paper.size - 1))
                }.disabled(paper.size <= 15)
                Text(ar(paper.size)).font(.titleInk(18))
                RoundButton("plus", "تكبير الخط", fill: Ink.canvas, size: 34) {
                    store.set("size", min(40, paper.size + 1))
                }.disabled(paper.size >= 40)
            }
            Spacer(minLength: 0)
            quick("ليلي", icon: "moon", on: colors.dark) { store.toggleNight() }
            quick("تركيز", icon: "ruler", on: paper.ruler) { store.set("ruler", paper.ruler ? 0 : 1) }
        }
        .padding(.horizontal, 6).background(Ink.card, in: RoundedRectangle(cornerRadius: 18))
    }

    private func quick(_ label: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon).font(.waqti(13, bold: true)).minimumScaleFactor(0.72).lineLimit(1)
                .foregroundColor(on ? .white : Ink.teal).padding(.vertical, 8).padding(.horizontal, 8)
                .background(on ? Ink.sea : Color.clear, in: Capsule()).frame(minHeight: 44)
        }.buttonStyle(Pressed()).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Where the slider stands: its chapter, and about how long is left of it.
    private var chapterLine: String? {
        guard reader.count > 1, !reader.book.pdf else { return nil }
        let page = Int(slider ?? Double(reader.page)) + 1
        let chapters = reader.card?.chapters ?? []
        let title = chapters.last { $0.page <= page }?.title
        let next = chapters.filter { $0.page > page }.map(\.page).min()
        let pace = store.pace(reader.book) > 0 ? store.pace(reader.book) : 75
        let minutes = max(1, max(1, (next ?? reader.count + 1) - page) * pace / 60)
        let time = minutes < 60 ? minutesName(minutes).replacingOccurrences(of: "دقيقتان", with: "دقيقتين") : roughly(minutes)
        return [title, (next == nil ? "بقي في الكتاب نحو " : "بقي في الباب نحو ") + time].compactMap { $0 }.joined(separator: "  ·  ")
    }

    private var pageBar: some View {
        VStack(spacing: 0) {
            HStack {
                Button { reader.panel = .navigate } label: {
                    Text("ص \(ar(Int(slider ?? Double(reader.page)) + 1)) من \(ar(reader.count))")
                        .font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
                }
                Spacer()
                if !reader.place.isEmpty && !compact { Text(reader.place).font(.waqti(12)).foregroundColor(Ink.muted) }
            }.lineLimit(1).minimumScaleFactor(0.68)
            if let line = chapterLine, !compact {
                Text(line).font(.waqti(12)).foregroundColor(Ink.muted).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
            }
            HStack(spacing: 6) {
                RoundButton("chevron.backward", "السابق", fill: .clear, size: 30) { reader.turn(-1, store: store) }
                    .keyboardShortcut(.rightArrow, modifiers: []).accessibilityIdentifier("reader.previous")
                Slider(value: Binding(get: { slider ?? Double(reader.page) }, set: { slider = $0 }),
                       in: 0...Double(max(1, reader.count - 1)), step: 1) { changing in
                    if !changing, let value = slider {
                        reader.seek(Spot(page: Int(value)), store: store)
                        slider = nil
                    }
                }.tint(Ink.gold).disabled(reader.count < 2).accessibilityLabel("رقم الصفحة")
                RoundButton("chevron.forward", "التالي", fill: .clear, size: 30) { reader.turn(1, store: store) }
                    .keyboardShortcut(.leftArrow, modifiers: []).accessibilityIdentifier("reader.next")
            }
        }
    }

    private func tool(_ text: String, _ icon: String, gold: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: gold ? 22 : 18))
                    .foregroundColor(gold ? Ink.honey : Ink.teal).frame(width: 36, height: 36)
                    .background(gold ? Ink.sea : Color.clear, in: Circle())
                    .overlay(Circle().stroke(gold ? Ink.gold : Color.clear, lineWidth: 1))
                if !compact {
                    Text(text).font(.waqti(12, bold: true)).foregroundColor(Ink.teal).lineLimit(1).minimumScaleFactor(0.7)
                }
            }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(Pressed()).accessibilityLabel(text)
    }

    private var automaticControls: some View {
        HStack {
            RoundButton("pause", "توقّف", tint: .white, fill: .white.opacity(0.16)) { reader.center() }
            Spacer()
            RoundButton("minus", "أبطأ", tint: .white, fill: .white.opacity(0.12)) { store.set("rate", max(0, paper.rate - 1)) }
            Text("السرعة \(ar(paper.rate + 1))").font(.waqti(14)).foregroundColor(.white)
            RoundButton("plus", "أسرع", tint: .white, fill: .white.opacity(0.12)) { store.set("rate", min(14, paper.rate + 1)) }
        }.padding(9).background(Ink.deep.opacity(0.93), in: Capsule()).padding(14)
    }

    private func searchControls(_ trail: SearchTrail) -> some View {
        HStack(spacing: 2) {
            RoundButton("xmark", "اعتمد الموضع الحالي", tint: .white, fill: .white.opacity(0.11), size: 32) {
                reader.endSearch(back: false, store: store)
            }
            RoundButton("arrow.uturn.backward", "عُد إلى موضع القراءة", tint: Ink.honey, fill: .clear, size: 32) {
                reader.endSearch(back: true, store: store)
            }
            VStack(spacing: 2) {
                Text(trail.current.map { $0.text.slice($0.range) } ?? "").lineLimit(1).foregroundColor(.white)
                Text("\(ar(trail.index + 1)) من \(ar(trail.results.count))").foregroundColor(Ink.honey)
            }.font(.waqti(13, bold: true)).frame(maxWidth: .infinity)
            RoundButton("chevron.backward", "النتيجة السابقة", tint: .white, fill: .white.opacity(0.1), size: 34) {
                reader.nextMatch(-1, store: store)
            }.disabled(trail.index == 0)
            RoundButton("chevron.forward", "النتيجة التالية", tint: .white, fill: .white.opacity(0.1), size: 34) {
                reader.nextMatch(1, store: store)
            }.disabled(trail.index + 1 >= trail.results.count)
        }.padding(8).background(Ink.deep.ignoresSafeArea(edges: .bottom))
    }

    private var floatingButtons: some View {
        HStack {
            if reader.request.ward != nil {
                Chip("الوِرد", selected: true, icon: "checkmark.seal") { reader.panel = .ward }
            }
            Spacer(minLength: 3)
            if let spot = reader.backSpot {
                HStack(spacing: 2) {
                    Button("عُد إلى ص \(ar(spot.page + 1))") {
                        reader.go(spot, store: store)
                        reader.backSpot = nil
                    }.font(.waqti(13, bold: true)).foregroundColor(Ink.honey)
                    RoundButton("xmark", "أخفِ الرجوع", tint: .white, fill: .clear, size: 27) { reader.backSpot = nil }
                }.padding(.leading, 14).background(Ink.deep.opacity(0.94), in: Capsule())
            }
            Spacer(minLength: 3)
            if paper.ask && !book.pdf {
                RoundButton("questionmark.bubble", "اسأل عن الصفحة", tint: Ink.honey, fill: Ink.sea) { reader.panel = .ask }
            }
        }.padding(.horizontal, 12).padding(.bottom, 41)
    }

    @ViewBuilder private func panelContent(_ panel: ReaderPanel) -> some View {
        switch panel {
        case .appearance: AppearancePanel(reader: reader)
        case .navigate, .mark: NavigationPanel(reader: reader)
        case .search: SearchPanel(reader: reader)
        case .selected(let value): PassagePanel(reader: reader, selection: value)
        case .foot(let text): Panel("الحاشية") { Text(text).font(.manuscript(23)).lineSpacing(7).textSelection(.enabled) }
        case .narrator(let id): NarratorPanel(id: id)
        case .ask: StudyPanel(reader: reader)
        case .note: ReaderNotebook(reader: reader)
        case .end: EndPanel(reader: reader)
        case .ward: ReaderWardPanel(reader: reader)
        case .time: SessionPanel(reader: reader)
        }
    }

    private func exit() {
        reader.save(store)
        store.pop()
    }

    private func updateScreen() {
        let awake = reader.visible && reader.active && !reader.sleeping && !store.focusVisible
        ScreenLease.set(lease, active: awake)
        guard awake && paper.light >= 0 else { restoreLight(); return }
        let screen = UIScreen.main
        if brightness == nil { brightness = screen.brightness }
        let level = CGFloat(max(1, paper.light)) / 100
        screen.brightness = level
        writtenLight = level
    }

    private func restoreLight() {
        if let old = brightness, let applied = writtenLight, abs(UIScreen.main.brightness - applied) < 0.02 {
            UIScreen.main.brightness = old
        }
        brightness = nil
        writtenLight = nil
    }
}

private struct PDFNight: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.colorInvert().hueRotation(.degrees(180)) }
        else { content }
    }
}

private struct FocusRuler: View {
    @Binding var position: CGFloat
    let height: CGFloat
    var body: some View {
        GeometryReader { box in
            let band = min(box.size.height * 0.6, height)
            let center = box.size.height * position
            ZStack {
                VStack(spacing: 0) {
                    Color.black.opacity(0.24).frame(height: max(0, center - band / 2))
                    Color.clear.frame(height: band).overlay(Rectangle().stroke(Ink.gold.opacity(0.35), lineWidth: 1))
                    Color.black.opacity(0.24)
                }.allowsHitTesting(false)
                Image(systemName: "arrow.up.and.down")
                    .font(.footnote.bold()).foregroundColor(Ink.darkGold).frame(width: 28, height: 44)
                    .background(Ink.leaf, in: Capsule())
                    .position(x: 16, y: center)
                    .gesture(DragGesture(coordinateSpace: .named("focus-ruler")).onChanged { drag in
                        position = (drag.location.y / max(1, box.size.height)).bounded(0.12...0.88)
                    })
                    .accessibilityLabel("موضع مسطرة التركيز")
                    .accessibilityAdjustableAction { dir in
                        position = (position + (dir == .increment ? 0.07 : -0.07)).bounded(0.12...0.88)
                    }
            }.coordinateSpace(name: "focus-ruler")
        }
    }
}

/// Faint lines in the place of the text until it comes.
private struct PageOnItsWay: View {
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 27) {
            ForEach(0..<11, id: \.self) { i in
                Capsule().fill(color.opacity(0.09)).frame(height: 10).padding(.trailing, i % 4 == 3 ? 150 : CGFloat(i * 7 % 5) * 5)
            }
            Spacer(minLength: 0)
            SlowNote(what: "تُجلب الصفحة", color: color.opacity(0.66)).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 28).padding(.top, 70).padding(.bottom, 40)
        .accessibilityElement(children: .combine)
    }
}

/// The first book ever opened: how a page turns and where the tools are. Shown once; any touch hides it.
private struct FirstLook: View {
    let done: () -> Void
    @State private var shown = false
    @State private var sway = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GeometryReader { size in
            VStack(spacing: 18) {
                HStack(spacing: 0) {
                    edge("chevron.left", "الصفحة التالية", -1).frame(width: size.size.width * 0.25)
                    fold
                    VStack(spacing: 42) {
                        tip("textformat.size", "المس الوسط", "تظهر الأدوات: الخط والفهرس والبحث والسؤال")
                        tip("hand.point.up.left", "اضغط مطوّلًا ثم اسحب", "لتحدّد ما شئت، فتظلّله أو تنسخه أو تسأل عنه")
                    }.padding(.horizontal, 12).frame(maxWidth: .infinity)
                    fold
                    edge("chevron.right", "الصفحة السابقة", 1).frame(width: size.size.width * 0.25)
                }
                .environment(\.layoutDirection, .leftToRight).frame(maxHeight: .infinity)
                Text("المس الحافة أو اسحب الورقة بإصبعك").font(.waqti(14)).foregroundColor(.white.opacity(0.82))
                ActionButton("ابدأ القراءة", "book", tint: .gilded, action: done)
                    .accessibilityIdentifier("reader.first").padding(.horizontal, 30).padding(.bottom, 14).rtl()
            }
        }
        .background(Ink.deep.opacity(0.97).ignoresSafeArea())
        .contentShape(Rectangle()).onTapGesture(perform: done)
        .opacity(shown ? 1 : 0)
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeOut(duration: 0.42)) { shown = true }
            if !reduce { withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { sway = true } }
        }
    }

    private var fold: some View {
        Line().stroke(Ink.honey.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: [5, 7])).frame(width: 1.2).padding(.vertical, 60)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in p.move(to: CGPoint(x: rect.midX, y: rect.minY)); p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) }
        }
    }

    private func edge(_ icon: String, _ title: String, _ side: CGFloat) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundColor(Ink.honey)
                .frame(width: 50, height: 50).overlay(Circle().stroke(Ink.gold, lineWidth: 1.3)).offset(x: sway ? side * 5 : 0)
            Text(title).font(.waqti(14, bold: true)).foregroundColor(.white).multilineTextAlignment(.center)
        }
    }

    private func tip(_ icon: String, _ title: String, _ line: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 26)).foregroundColor(Ink.honey)
            Text(title).font(.titleInk(19)).foregroundColor(.white)
            Text(line).font(.waqti(14)).foregroundColor(.white.opacity(0.82))
        }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}
