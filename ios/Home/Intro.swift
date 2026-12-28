import SwiftUI

/// The first start, after the opening: the initiative, then the café it began in, then two questions about the reader's tastes, then his own goal.
/// The sky stays where it is and the pages pass over it. Opened again from «عن وقتي ثمين» it is the introduction alone.
struct Intro: View {
    enum Leaf { case initiative, place, likes, reader, goal }
    @EnvironmentObject private var store: Store
    @State private var page = 0
    @State private var changed: Taste?
    private let pages: [Leaf]
    private let done: (Bool) -> Void

    init(again: Bool = false, begin: @escaping () -> Void) {
        pages = again ? [.initiative, .place] : [.initiative, .place, .likes, .reader, .goal]
        done = { _ in begin() }
    }

    /// The two questions alone: after signing in, or when the reader changes what he told. It is said whether he told anything.
    init(tastes done: @escaping (Bool) -> Void) {
        pages = [.likes, .reader]
        self.done = done
    }

    private var taste: Taste { changed ?? store.taste }
    private var answers: Binding<Taste> { Binding(get: { taste }, set: { changed = $0 }) }
    private var asks: Bool { pages.contains(.likes) }
    private var end: Bool { page == pages.count - 1 }
    private var telling: Bool { pages[page] == .initiative || pages[page] == .place }

    private func finish() {
        let said = taste
        if asks, said.told || store.taste.told { store.tell(said) }
        done(said.told)
    }

    /// Past the introduction to the questions, past the questions to the goal. Who opened them himself closes them.
    private func leave() {
        guard let goal = pages.firstIndex(of: .goal) else { done(false); return }
        page = telling ? pages.firstIndex(of: .likes) ?? goal : goal
    }

    var body: some View {
        GeometryReader { screen in
            let safe = screen.safeAreaInsets
            ZStack {
                OpeningSky(style: store.sky)
                Slides(count: pages.count, at: $page, swipe: pages[page] != .goal) { i in
                    switch pages[i] {
                    case .initiative: InitiativePage().padding(safe)
                    case .place: PlacePage(safe: safe)
                    case .likes: LikesPage(taste: answers).padding(safe)
                    case .reader: ReaderPage(taste: answers).padding(safe)
                    case .goal: Welcome(begin: finish).padding(safe)
                    }
                }
                if pages[page] != .goal {
                    VStack(spacing: 16) {
                        Button { leave() } label: {
                            Text(!pages.contains(.goal) && (telling || store.taste.told) ? "أغلق" : "تخطَّ").font(.waqti(15, bold: true)).foregroundColor(.white.opacity(0.88))
                                .padding(.horizontal, 14).frame(minHeight: 44)
                        }
                        .buttonStyle(Pressed()).frame(maxWidth: .infinity, alignment: .trailing).accessibilityIdentifier("intro.skip")
                        Spacer()
                        Dots(count: pages.count, at: page)
                        ActionButton(!end ? "التالي" : asks ? "اقترح لي كتبًا" : "تمّ", tint: .gilded) { if end { finish() } else { page += 1 } }.frame(maxWidth: 402).accessibilityIdentifier("intro.next")
                    }
                    .padding(.horizontal, 24).padding(.bottom, 14).padding(safe)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: page)
            .ignoresSafeArea()
        }
    }
}

/// What the dots and «التالي» take from the foot of a page.
private let bar: CGFloat = 98

/// A question fills a page: its title, then what may be chosen. What finds no room is scrolled.
private struct Question<Options: View>: View {
    let title: String, line: String
    @ViewBuilder let options: (_ wide: Bool, _ short: Bool) -> Options

    var body: some View {
        GeometryReader { geo in
            let h = max(0, geo.size.height - bar), wide = geo.size.width >= 600, short = h < 440
            ScrollView(showsIndicators: false) {
                VStack(spacing: short ? 8 : 12) {
                    Text(title).font(.titleInk(short ? 25 : 30)).foregroundColor(Ink.honey).accessibilityAddTraits(.isHeader)
                    if !short { Text(line).font(.waqti(16)).foregroundColor(.white.opacity(0.9)).padding(.bottom, 6) }
                    options(wide, short).frame(maxWidth: wide ? 760 : 460)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22).padding(.top, short ? 6 : 46).padding(.bottom, 6)
                .frame(maxWidth: .infinity, minHeight: h)
            }
            .frame(height: h)
        }
    }
}

private struct LikesPage: View {
    @Binding var taste: Taste

    var body: some View {
        Question(title: "ماذا تحب أن تقرأ؟", line: "اختر ما شئت، فنقترح لك كتبًا منه") { wide, short in
            let columns = wide ? 4 : 2
            VStack(spacing: short ? 8 : 10) {
                ForEach(0..<(Liking.all.count / columns), id: \.self) { row in
                    HStack(spacing: short ? 8 : 10) {
                        ForEach(0..<columns, id: \.self) { column in
                            let i = row * columns + column, like = Liking.all[i]
                            Option(title: like.title, line: short ? "" : like.line, icon: like.icon, on: taste.likes.contains(i), least: short ? 50 : 76) {
                                taste.likes.formSymmetricDifference([i])
                            }.accessibilityIdentifier("taste.like.\(i)")
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct ReaderPage: View {
    @Binding var taste: Taste

    var body: some View {
        Question(title: "أي قارئ أنت؟", line: "لنقترح ما يناسبك، لا ما يثقل عليك") { wide, short in
            let layout = wide ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: short ? 8 : 10))
            VStack(spacing: short ? 8 : 12) {
                layout {
                    ForEach(Taste.readers.indices, id: \.self) { i in
                        Option(title: Taste.readers[i].0, line: short ? "" : Taste.readers[i].1, icon: Taste.readers[i].2, on: taste.reader == i + 1, least: short ? 50 : 70) {
                            taste.reader = taste.reader == i + 1 ? 0 : i + 1
                        }.accessibilityIdentifier("taste.reader.\(i + 1)")
                    }
                }.fixedSize(horizontal: false, vertical: true)
                Text("وأي كتاب يناسبك الآن؟").font(.titleInk(short ? 19 : 22)).foregroundColor(Ink.honey).padding(.top, short ? 2 : 14).accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    ForEach(Taste.spans.indices, id: \.self) { i in
                        let on = taste.span == Taste.spans[i].1
                        Button { taste.span = Taste.spans[i].1 } label: {
                            Text(Taste.spans[i].0).font(.waqti(15, bold: on)).foregroundColor(.white).lineLimit(2).minimumScaleFactor(0.8)
                                .padding(.horizontal, 8).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 48)
                                .background(on ? chosen : Ink.deep.opacity(0.42), in: Capsule())
                                .overlay(Capsule().stroke(on ? Ink.honey : .white.opacity(0.14), lineWidth: 1.3))
                        }
                        .buttonStyle(Pressed()).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("taste.span.\(Taste.spans[i].1)")
                    }
                }.frame(maxWidth: 520)
            }
        }
    }
}

private let chosen = Color(rgb: 0x11737B)

/// What may be chosen. Its picture becomes a golden mark when it is.
private struct Option: View {
    let title: String, line: String, icon: String
    let on: Bool
    let least: CGFloat
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark" : icon).font(.system(size: 15, weight: on ? .bold : .medium))
                    .foregroundColor(on ? Ink.darkGold : Ink.honey).frame(width: 34, height: 34)
                    .background { if on { Circle().fill(Ink.leaf) } else { Circle().stroke(Ink.honey.opacity(0.5), lineWidth: 1.1) } }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.waqti(16, bold: true)).foregroundColor(.white)
                    if !line.isEmpty { Text(line).font(.waqti(13)).foregroundColor(.white.opacity(0.84)) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: least, maxHeight: .infinity)
            .background(on ? chosen : Ink.deep.opacity(0.42), in: shape)
            .overlay(shape.stroke(on ? Ink.honey : .white.opacity(0.14), lineWidth: 1.3))
        }
        .buttonStyle(Pressed()).accessibilityAddTraits(on ? .isSelected : [])
        .animation(.easeOut(duration: 0.18), value: on)
    }
}

private struct InitiativePage: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = max(0, geo.size.height - bar)
            let wide = w >= 540 && w > h * 1.12
            let side = max(90, wide ? min(260, w * 0.30, h * 0.60) : min(240, w * 0.50, h * 0.29))
            let layout = wide ? AnyLayout(HStackLayout(spacing: 28)) : AnyLayout(VStackLayout(spacing: 26))
            ScrollView(showsIndicators: false) {
                layout {
                    OfficialMark().frame(height: side * 1.5)
                    words.frame(maxWidth: 460)
                }
                .padding(.horizontal, 28).frame(maxWidth: .infinity, minHeight: h)
            }
            .frame(height: h)
        }
    }

    private var words: some View {
        VStack(spacing: 13) {
            Text("نقرأ الكتاب معًا").font(.titleInk(30)).foregroundColor(Ink.honey).accessibilityAddTraits(.isHeader)
            Text("«وقتي ثمين» مبادرة قراءة من جمعية الارتقاء الخيرية في إربد، بدأت عام ٢٠٢٠. نختار كتابًا، ونقسّمه أورادًا على أيام، فيختمه القرّاء معًا.")
                .font(.waqti(17)).foregroundColor(.white.opacity(0.94)).lineSpacing(6)
            HStack(alignment: .top, spacing: 6) {
                step("book", "كتاب واحد")
                step("calendar", "وِرد كل يوم")
                step("person.3", "نختمه معًا")
            }.padding(.top, 4)
            Text("قرأت المبادرة أكثر من ٥٠ كتابًا").font(.waqti(15, bold: true)).foregroundColor(Ink.honey)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundColor(Ink.honey)
                .frame(width: 50, height: 50).background(Ink.deep.opacity(0.42), in: Circle())
                .overlay(Circle().stroke(Ink.honey.opacity(0.55), lineWidth: 1.2))
            Text(title).font(.waqti(15, bold: true)).foregroundColor(.white)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

/// Its hall melts into the sky, then the logo, what it is and where it is.
private struct PlacePage: View {
    @ObservedObject private var desk = RakwaDesk.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var near = false
    let safe: EdgeInsets

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let wide = w >= 540 && w > h * 1.12
            ZStack(alignment: wide ? .leading : .top) {
                RakwaPhoto("hall").scaleEffect(near ? 1.07 : 1)
                    .frame(width: wide ? w * 0.52 : w, height: wide ? h : h * 0.47).clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: wide ? 0.62 : 0.55), .init(color: .clear, location: 1)],
                                         startPoint: wide ? .leading : .top, endPoint: wide ? .trailing : .bottom))
                // the clock of the phone and «تخطَّ» are written over the picture: a light shade at its top keeps them clear
                LinearGradient(colors: [Ink.deep.opacity(0.74), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: safe.top + 84).frame(maxHeight: .infinity, alignment: .top).accessibilityHidden(true)
                ScrollView(showsIndicators: false) {
                    words.environment(\.layoutDirection, .rightToLeft).frame(maxWidth: 460).padding(.horizontal, wide ? 18 : 28)
                        .frame(maxWidth: .infinity, minHeight: max(0, h - bar - safe.bottom - (wide ? safe.top : h * 0.39)))
                }
                .padding(.top, wide ? safe.top : h * 0.39).padding(.bottom, bar + safe.bottom)
                .frame(width: wide ? w * 0.48 : w).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(width: w, height: h)
        }
        .environment(\.layoutDirection, .leftToRight) // the picture is on the left of a wide screen, in every language
        .onAppear { if !still { withAnimation(.easeOut(duration: 9)) { near = true } } }
        .task { await desk.refresh() }
    }

    private var words: some View {
        VStack(spacing: 14) {
            RakwaLogo(height: 44)
            Text("مقهى ومكتبة في إربد، منها انطلقت المبادرة. آلاف العناوين على رفوفها، وجلسات هادئة للقراءة والدراسة، ومعها القهوة.")
                .font(.waqti(17)).foregroundColor(.white.opacity(0.94)).lineSpacing(6).multilineTextAlignment(.center)
            if let place = desk.place {
                VStack(alignment: .leading, spacing: 10) {
                    told("mappin.and.ellipse", place.place)
                    told("clock", place.door().text)
                }
                .padding(.horizontal, 16).padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
                .background(Ink.deep.opacity(0.46), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            Text("صورها ومواعيدها وموقعها في صفحتها داخل التطبيق").font(.waqti(14)).foregroundColor(Ink.honey).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func told(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 17)).foregroundColor(Ink.honey).frame(width: 24)
            Text(text).font(.waqti(15)).foregroundColor(.white)
        }.accessibilityElement(children: .combine)
    }
}
