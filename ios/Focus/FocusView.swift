import SwiftUI

private extension View {
    func measureClockHeight(_ value: Binding<CGFloat>) -> some View {
        background {
            GeometryReader { box in
                Color.clear
                    .onAppear { value.wrappedValue = ceil(box.size.height) }
                    .onChange(of: box.size.height) { height in
                        let next = ceil(height)
                        if value.wrappedValue != next { value.wrappedValue = next }
                    }
            }
        }
    }
}

private enum FocusPane: String, Identifiable {
    case options, sounds, books, manual, paper, page, goal, sky, duration, studio
    var id: String { rawValue }
}

struct FocusView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var clock: FocusClock
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var motion = MotionReader()
    @State private var snapshot: ClockFace?
    @State private var pane: FocusPane?
    @State private var sound: Ambience = .quiet
    @State private var faceControl = false
    @State private var lastTouch = Date()
    @State private var calm = false
    @State private var angle = 0.0
    @State private var turning = false
    @State private var rotation: Task<Void, Never>?
    @State private var screenOwner = UUID()
    @State private var visible = false
    @State private var bell = Reminders.Access.unasked
    @State private var confirmReset = false
    @State private var customTime = 25
    @State private var timeEntry = ""
    @State private var previousStars: Int?
    @State private var flare: Double = 1
    @State private var headerHeight: CGFloat = 44
    @State private var captionHeight: CGFloat = 119
    @State private var controlsHeight: CGFloat = 222
    @State private var overrun = false
    @AppStorage("show.focus.activity") private var showActivity = false
    @AppStorage("focus.full") private var full = false

    private var state: ClockFace { snapshot ?? clock.face() }
    private var orbit: ReadingOrbit {
        ReadingOrbit(target: store.goal, saved: store.minutes, seconds: state.rest == 0 && state.begun ? state.seconds : 0)
    }

    private func chooseTime(_ n: Int, rounds: Int) {
        guard !state.begun, !turning else { return }
        clock.configure(minutes: n, rounds: rounds)
        customTime = n > 0 ? n : orbit.session
    }

    private func editTime() {
        guard !state.begun, !turning else { return }
        timeEntry = ar(customTime)
        pane = .duration
    }

    private var book: Book? { store.find(clock.record.bookID) }
    /// the whole screen while it counts: no bars and no buttons; one touch brings them back
    private var whole: Bool { full && state.running && !state.finished }

    private func widen(_ on: Bool) {
        full = on
        if on { lastTouch = Date().addingTimeInterval(-60) } else { wake() }
    }

    var body: some View {
        GeometryReader { box in
            let layout = ClockLayout(size: box.size, accessible: typeSize.isAccessibilitySize, calm: calm, full: calm && whole,
                                     header: headerHeight, caption: captionHeight, controls: controlsHeight)
            ZStack {
                NightSky(horizon: 0.67, glowX: layout.wide ? 0.72 : 0.5, glowY: layout.wide ? 0.5 : 0.34, style: store.sky,
                         words: layout.wide ? CGRect(x: 0, y: 0, width: 0.56, height: 1) : CGRect(x: 0, y: 0.5, width: 1, height: 0.5),
                         moon: layout.wide ? CGPoint(x: 0.6, y: 0.26) : CGPoint(x: 0.105, y: 0.15)).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: layout.gap) {
                        if !calm { header.measureClockHeight($headerHeight) }
                        if layout.wide {
                            HStack(spacing: 14) {
                                centerpiece(layout).frame(width: layout.columnWidth)
                                controls(compact: layout.compact).frame(width: layout.columnWidth)
                            }.frame(minHeight: layout.middleHeight)
                        } else {
                            centerpiece(layout).frame(minHeight: layout.middleHeight)
                            if !calm { controls(compact: layout.compact).measureClockHeight($controlsHeight) }
                        }
                    }
                    .frame(minHeight: layout.innerHeight)
                    .readingWidth(layout.wide ? 1000 : 530)
                    .padding(.vertical, layout.inset)
                }
                if calm {
                    Color.black.opacity(0.001).ignoresSafeArea().contentShape(Rectangle())
                        .onTapGesture { wake() }
                        .accessibilityLabel("إظهار أزرار الساعة")
                }
            }
            .animation(reduce ? nil : .easeInOut(duration: 0.65), value: calm)
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in
                if !calm { lastTouch = Date() }
            })
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(whole)
        .persistentSystemOverlays(whole ? .hidden : .automatic)
        .accessibilityAction(.escape) { close() }
        .onAppear {
            visible = true
            snapshot = clock.face()
            customTime = clock.record.target > 0 ? clock.record.target : orbit.session
            setActivity()
        }
        .onDisappear {
            visible = false
            rotation?.cancel()
            setActivity()
        }
        .onChange(of: phase) { _ in setActivity() }
        .task(id: phase) { bell = await Reminders.access() }
        .onChange(of: sound) { _ in setActivity() }
        .onChange(of: clock.record) { _ in
            snapshot = clock.face()
            wake()
            setActivity()
        }
        .task(id: clock.record) { await poll() }
        .task(id: orbit.stars) { await lightStar() }
        .task(id: "\(motion.faceDown)-\(faceControl)-\(phase == .active)-\(pane == nil)") {
            guard faceControl, phase == .active, pane == nil else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            guard visible, !turning else { return }
            if motion.faceDown && !clock.isRunning && clock.face().rest == 0 {
                start()
            } else if !motion.faceDown && clock.isRunning {
                clock.pause()
                Sensory.shared.tap()
            }
        }
        .sheet(item: $pane, onDismiss: wake) { item in
            sheet(item).presentationDetents([.medium, .large])
                .preferredColorScheme(nil)
        }
        .confirmationDialog("هل كنت تقرأ كل هذا الوقت؟", isPresented: $overrun, titleVisibility: .visible) {
            Button("نعم، احسبها كلها") { clock.finish(in: store); close() }
            Button("احسب \(minutesName(clock.allowed)) فقط") { clock.finish(in: store, most: clock.allowed); close() }
            Button("العودة إلى الساعة", role: .cancel) {}
        } message: {
            Text("مضى على الساعة \(minutesName((state.seconds + 30) / 60)). إن كنت نسيتها فاحسب ما قرأته وحده.")
        }
        .confirmationDialog("إلغاء الجلسة؟", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("إلغاء من دون تسجيل", role: .destructive) { clock.reset(); close() }
            Button("متابعة", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            RoundButton("arrow.backward", "رجوع", tint: .white, fill: .white.opacity(0.13)) { close() }
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityIdentifier("focus.close")
            Spacer()
            Text("ساعة القراءة").font(.titleInk(19)).foregroundColor(.white)
                .lineLimit(2).minimumScaleFactor(0.8)
            Spacer()
            RoundButton("hourglass", "الساعات والرمل", tint: .white, fill: .white.opacity(0.13)) { pane = .studio }
                .accessibilityIdentifier("focus.studio")
            if state.running {
                RoundButton(full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                            full ? "اخرج من ملء الشاشة" : "ملء الشاشة",
                            tint: full ? Ink.honey : .white, fill: .white.opacity(0.13)) { widen(!full) }
                    .accessibilityIdentifier("focus.full")
            } else {
                RoundButton("paintpalette", "سماء القراءة", tint: .white, fill: .white.opacity(0.13)) { pane = .sky }
                    .accessibilityIdentifier("focus.sky")
            }
            RoundButton("slider.horizontal.3", "خيارات الجلسة", tint: .white, fill: .white.opacity(0.13)) { pane = .options }
        }
        .padding(.horizontal, 18)
    }

    private func centerpiece(_ layout: ClockLayout) -> some View {
        let diameter = layout.diameter
        return VStack(spacing: layout.gap) {
            GlassDial(kind: store.glass, material: store.readingSand, progress: state.fraction, sand: displaySand,
                      flowing: pane != .studio && ((state.running && !state.finished) || state.rest > 0),
                      angle: turning || angle != 0 ? angle : nil, lean: reduce ? 0 : motion.lean,
                      start: clock.record.started, daily: orbit.fraction, flare: flare,
                      motion: state.canFlip || turning || angle != 0 ? nil : clock.sandMotion())
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
                .gesture(rotationGesture(diameter))
                .onTapGesture { if state.canFlip && !turning { flip() } else { wake() } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(GlassFinish.all[store.glass].name)
                .accessibilityValue(state.display + "، " + ar(orbit.stars) + " من أربع نجمات")
                .accessibilityAction { toggle() }
            VStack(spacing: layout.compact ? 1 : 4) {
                Text(state.display).font(.custom("KFGQPCKSAExtra-Extra", size: layout.numeralSize, relativeTo: .largeTitle))
                    .foregroundColor(Color(rgb: 0xFFFADE)).lineLimit(1).minimumScaleFactor(0.55)
                    .monospacedDigit().environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel("الوقت \(state.display)")
                    .onTapGesture { editTime() }
                Text(!state.begun && faceControl ? "ضع الهاتف على وجهه لتبدأ" : calm ? orbit.dayLabel : state.description)
                    .font(.waqti(15)).foregroundColor(Ink.honey).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9)
                if state.rounds > 1 {
                    Text("الجولة \(ar(state.completed + 1)) من \(ar(state.rounds))")
                        .font(.waqti(13, bold: true)).foregroundColor(.white.opacity(0.8))
                }
            }.measureClockHeight($captionHeight)
        }.frame(maxWidth: .infinity)
    }

    private var displaySand: Double {
        if turning || angle != 0 { return abs(angle) < 90 ? 1 : 0 }
        return state.canFlip ? 1 : state.fraction
    }

    private var presets: some View {
        HStack(spacing: 0) {
            ForEach([15, 25, 45, 60, 0], id: \.self) { m in
                let on = state.target == m
                Button { chooseTime(m, rounds: clock.record.rounds) } label: {
                    Text(m == 0 ? "مفتوح" : ar(m))
                        .font(.waqti(14, bold: on)).lineLimit(1).minimumScaleFactor(0.65)
                        .foregroundColor(on ? Ink.darkGold : .white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background { if on { Capsule().fill(Ink.leaf) } }
                }
                .accessibilityLabel(m == 0 ? "وقت مفتوح" : "\(ar(m)) دقيقة")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(Ink.deep.opacity(0.45), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.15)))
    }

    private func controls(compact: Bool) -> some View {
        let primary: CGFloat = compact ? 64 : 76
        let secondary: CGFloat = compact ? 46 : 52
        return VStack(spacing: compact ? 9 : 15) {
            if !state.begun {
                HStack(spacing: 7) {
                    presets
                    RoundButton("timer", "تحديد مدة الجلسة", tint: .white, fill: .white.opacity(0.13), size: 44) { editTime() }
                        .accessibilityIdentifier("focus.duration")
                }
            }
            OrbitStrip(orbit: orbit, before: !state.begun, selected: state.target == orbit.session && state.rounds == 1) {
                chooseTime(orbit.session, rounds: 1)
            }
            HStack(spacing: 8) {
                Button { pane = .books } label: {
                    HStack(spacing: 12) {
                        if let book {
                            Cover(book: book, width: compact ? 30 : 36)
                        } else {
                            Image(systemName: "book.closed").font(.title2).frame(width: 36).foregroundColor(Ink.honey)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(book?.shortTitle ?? "أي كتاب تقرأ؟").font(.titleInk(17)).foregroundColor(.white)
                                .lineLimit(compact && !typeSize.isAccessibilitySize ? 1 : 2)
                            Text(book?.author.or("كتابك") ?? "اختره ليُحسب له وقتك")
                                .font(.waqti(13)).foregroundColor(.white.opacity(0.8)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(Pressed())
                if let book, book.readable {
                    Button("اقرأ") {
                        clock.finish(in: store, show: false, most: clock.forgotten ? clock.allowed : 600)
                        close()
                        store.open(book)
                    }.font(.waqti(14, bold: true)).foregroundColor(Ink.sea)
                        .padding(.horizontal, 16).padding(.vertical, 8).background(.white, in: Capsule())
                } else {
                    Image(systemName: "chevron.forward").foregroundColor(.white.opacity(0.7)).font(.footnote)
                }
            }
            .padding(compact ? 8 : 12).background(Ink.deep.opacity(0.39), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.17)))
            HStack(spacing: compact ? 22 : 26) {
                RoundButton(!state.begun ? "calendar.badge.plus" : state.seconds >= 30 ? "checkmark" : "xmark",
                            !state.begun ? "سجّل وقتًا مضى" : "أنه الجلسة",
                            tint: .white, fill: .white.opacity(0.13), size: secondary) {
                    if !state.begun { pane = .manual }
                    else if state.seconds < 30 && state.rest == 0 { confirmReset = true }
                    else if book?.paper == true && state.seconds >= 30 { clock.pause(); pane = .page }
                    else { finish() }
                }
                Button { toggle() } label: {
                    Image(systemName: state.canBreak ? "cup.and.saucer" : state.running ? "pause" : "play")
                        .font(.system(size: 26, weight: .medium)).foregroundColor(Ink.darkGold)
                        .frame(width: primary, height: primary).background(Ink.leaf, in: Circle())
                        .shadow(color: .black.opacity(0.28), radius: 13, y: 5)
                }
                .accessibilityLabel(state.canBreak ? "استراحة خمس دقائق" : state.running ? "توقّف مؤقّتًا" : state.rest > 0 ? "تجاوز الاستراحة" : "ابدأ")
                .buttonStyle(Pressed()).disabled(turning)
                .accessibilityIdentifier("focus.play")
                RoundButton(sound.icon, "صوت الجلسة، " + sound.rawValue,
                            tint: sound == .quiet ? .white : Ink.honey, fill: .white.opacity(0.13), size: secondary) { pane = .sounds }
            }
            if state.canBreak {
                Text("احفظ الجولة وخذ استراحة خمس دقائق").font(.waqti(14)).foregroundColor(Ink.honey)
            }
        }.padding(.horizontal, compact ? 13 : 20)
    }

    private func rotationGesture(_ diameter: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard state.canFlip, !turning, !calm else { return }
                let r = diameter / 2
                let a = atan2(value.startLocation.y - r, value.startLocation.x - r)
                let b = atan2(value.location.y - r, value.location.x - r)
                let delta = Double(atan2(sin(b - a), cos(b - a))) * 180 / .pi
                if abs(angle) > 145 && abs(delta) > 140 && angle.sign != delta.sign { return }
                angle = delta
            }
            .onEnded { _ in
                if abs(angle) >= 85 && state.canFlip { flip() }
                else if !turning { animate(to: 0, launch: false) }
            }
    }

    private func toggle() {
        guard !turning else { return }
        wake()
        if state.canBreak && clock.forgotten { clock.pause(); overrun = true }
        else if state.canBreak { clock.finish(in: store, takeBreak: true) }
        else if state.running { clock.pause() }
        else if state.canFlip || state.rest > 0 { flip() }
        else { start() }
    }

    private func flip() {
        if !turning { animate(to: angle < 0 ? -180 : 180, launch: true) }
    }

    private func animate(to destination: Double, launch: Bool) {
        rotation?.cancel()
        turning = true
        let from = angle
        rotation = Task {
            if !reduce {
                let duration = max(0.18, abs(destination - from) / 240)
                let start = ContinuousClock.now
                while !Task.isCancelled {
                    let delta = start.duration(to: .now).components
                    let time = Double(delta.seconds) + Double(delta.attoseconds) / 1e18
                    let t = min(1, time / duration)
                    angle = from + (destination - from) * t * t * (3 - 2 * t)
                    if t >= 1 { break }
                    do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                }
            }
            guard !Task.isCancelled, visible else { return }
            if launch { start() }
            angle = 0
            turning = false
        }
    }

    private func start() {
        clock.start()
        Sensory.shared.tap()
        // The first session that has an end is the time to ask whether that end may be told outside the app. The system asks only once.
        if bell == .unasked && clock.record.target > 0 && !motion.faceDown && !store.isPreview { allowBell() }
    }

    private func allowBell() {
        Task {
            bell = await Reminders.authorize() ? .allowed : .blocked
            if bell == .allowed { clock.persist() }
        }
    }

    private func finish() {
        if clock.forgotten { clock.pause(); overrun = true; return }
        clock.finish(in: store)
        close()
    }

    private func close() {
        pane = nil
        store.focusVisible = false
    }

    private func setActivity() {
        let active = visible && phase == .active
        ScreenLease.set(screenOwner, active: active)
        if active { motion.start() } else { motion.stop() }
        Sensory.shared.play(active && clock.isRunning ? sound : .quiet)
    }

    private func wake() {
        lastTouch = Date()
        calm = false
    }

    private func lightStar() async {
        let current = orbit.stars
        let gained = current > (previousStars ?? current)
        previousStars = current
        flare = 1
        guard gained, !reduce, state.running, phase == .active else { return }
        for step in 0...28 {
            guard !Task.isCancelled, phase == .active else { return }
            flare = Double(step) / 28
            do { try await Task.sleep(for: .milliseconds(38)) } catch { return }
        }
    }

    private func poll() async {
        while !Task.isCancelled {
            let value = clock.face()
            if snapshot != value { snapshot = value }
            if phase == .active && visible {
                let shouldHide = value.running && !voiceOver && !value.finished && pane == nil &&
                    Date().timeIntervalSince(lastTouch) > (full ? 4 : 12)
                if calm != shouldHide { calm = shouldHide }
            }
            do { try await Task.sleep(for: .seconds(value.running || value.rest > 0 ? max(0.002, clock.nextTick) : 1)) } catch { return }
        }
    }

    @ViewBuilder private func sheet(_ item: FocusPane) -> some View {
        switch item {
        case .options: options
        case .studio: ClockStudio { pane = nil }
        case .sky:
            Panel("سماء القراءة") {
                SkyCollection(compact: true)
                ActionButton("العودة للساعة", "hourglass") { pane = nil }
            }
        case .duration:
            Panel("مدة الجلسة") {
                Hint("اختر من دقيقة إلى ١٨٠ دقيقة. يمكنك تغييرها قبل البدء.")
                HStack {
                    RoundButton("minus", "أنقص دقيقة") {
                        timeEntry = ar(((timeEntry.number ?? 1).bounded(1...181) - 1).bounded(1...180))
                    }
                    TextField("عدد الدقائق", text: $timeEntry).keyboardType(.numberPad).field()
                        .onChange(of: timeEntry) { raw in
                            let text = String(raw.filter { $0.wholeNumberValue != nil }.prefix(3))
                            if text != raw { timeEntry = text }
                        }
                    RoundButton("plus", "أضف دقيقة") {
                        timeEntry = ar((timeEntry.number ?? 0).bounded(0...179) + 1)
                    }
                }
                ActionButton("ضبط المدة", "timer") {
                    guard let n = timeEntry.number, (1...180).contains(n) else { return }
                    chooseTime(n, rounds: clock.record.rounds)
                    pane = nil
                }.disabled(!(1...180).contains(timeEntry.number ?? 0))
                ActionButton(orbit.shortLabel, "target", tint: .secondary) {
                    chooseTime(orbit.session, rounds: 1)
                    pane = nil
                }
            }
        case .sounds:
            Panel("صوت يرافقك") {
                ForEach(Ambience.allCases) { choice in
                    RowAction(icon: choice.icon, title: choice.rawValue, detail: sound == choice ? "الصوت المختار" : "") {
                        sound = choice
                        pane = nil
                    }
                }
                Hint("يعمل الصوت عند تشغيل الساعة وفتح شاشتها.")
            }
        case .books:
            Panel("أي كتاب تقرأ؟") {
                RowAction(icon: "hourglass", title: "بلا كتاب محدد") { clock.choose(nil); pane = nil }
                ForEach((store.books.filter(\.paper) + store.recent + store.books).unique().prefix(32)) { b in
                    RowAction(icon: b.id == book?.id ? "checkmark.circle.fill" : "book.closed",
                              title: b.shortTitle, detail: b.author) { clock.choose(b); pane = nil }
                }
                ActionButton("أضف كتابًا ورقيًا", "plus", tint: .secondary) { pane = .paper }
            }
        case .paper:
            PaperBookForm { selected in clock.choose(selected); pane = nil }
        case .page:
            if let book {
                PaperProgressForm(book: book, allowSkip: true) { pane = nil; finish() }
            }
        case .manual:
            ManualTime(book: book) { pane = nil; close() }
        case .goal:
            GoalForm { pane = nil }
        }
    }

    private var options: some View {
        Panel("خيارات الجلسة") {
            if !state.begun {
                NumberSetting(title: "مدة مخصّصة بالدقائق", value: customTime, bounds: 1...180) { n in
                    customTime = n
                    clock.configure(minutes: n, rounds: clock.record.rounds)
                }
                if state.target != 0 {
                    Heading("جولات بينها استراحة خمس دقائق")
                    Choices(["واحدة", "جولتان", "٣ جولات", "٤ جولات"], state.rounds - 1) { n in
                        clock.configure(minutes: state.target, rounds: n + 1)
                    }
                }
            } else { Hint("يمكنك تغيير المدّة وعدد الجولات قبل بدء جلسة جديدة.") }
            Toggle("ملء الشاشة عند العد", isOn: $full)
            RowAction(icon: "paintpalette", title: "سماء القراءة") { pane = .sky }
            if motion.available {
                Toggle("ابدأ بقلب الهاتف على وجهه", isOn: $faceControl)
                if faceControl { Hint("تعمل هذه الخاصية في شاشة الساعة وتتوقف الجلسة مؤقتًا عند رفع الهاتف.") }
            }
            switch bell {
            case .unasked:
                RowAction(icon: "bell", title: "تنبيه عند انتهاء الوقت", detail: "السماح بتذكيرك إذا غادرت التطبيق") { allowBell() }
            case .allowed: Hint("يصلك تنبيه عند انتهاء الوقت إذا غادرت التطبيق.", icon: "bell")
            case .blocked: NoticesOff("الإشعارات مغلقة، فلن يصلك تنبيه انتهاء الجلسة. اسمح بها من إعدادات الجهاز.")
            }
            if #available(iOS 16.2, *) {
                Toggle("اعرض المؤقّت على شاشة القفل", isOn: $showActivity)
                    .onChange(of: showActivity) { _ in clock.persist() }
                if showActivity && !LiveSession.available {
                    Hint("الأنشطة المباشرة غير متاحة على هذا الجهاز أو مغلقة في الإعدادات.")
                }
            }
            RowAction(icon: "target", title: "وِردي اليومي", detail: "\(ar(store.goal)) دقيقة") { pane = .goal }
            RowAction(icon: "chart.bar", title: "رحلتي") { close(); store.push(.journey) }
        }
    }
}
