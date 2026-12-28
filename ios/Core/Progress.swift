import Foundation

extension Store {
    var quests: [Quest] {
        let index = Day.distance("1970-01-01", day)
        let first = Quest(id: 0, title: "أتمّ وِرد اليوم", prize: 10, value: minutes, target: goal, unit: "د")
        let second: Quest
        switch index % 3 {
        case 0: second = Quest(id: 1, title: "اقرأ عشر صفحات", prize: 8, value: pages(on: day), target: 10, unit: "ص")
        case 1: second = Quest(id: 1, title: "جلسة واحدة من ١٥ دقيقة", prize: 12, value: data.int("long-" + day), target: 15, unit: "د")
        default: second = Quest(id: 1, title: "اقرأ خمس صفحات", prize: 5, value: pages(on: day), target: 5, unit: "ص")
        }
        let third = index.isMultiple(of: 2)
            ? Quest(id: 2, title: "احفظ مقتطفًا أعجبك", prize: 5, value: data.int("qt-" + day), target: 1, unit: "")
            : Quest(id: 2, title: "زِد خمس دقائق على وِردك", prize: 10, value: minutes, target: goal + 5, unit: "د")
        return [first, second, third]
    }

    func claimed(_ quest: Quest) -> Bool { data.flag("quest-\(day)-\(quest.id)") }

    func claim(_ id: Int) {
        refreshDay()
        guard let q = quests.first(where: { $0.id == id }), q.complete, !claimed(q) else { return }
        edit { shelf in
            shelf["quest-\(day)-\(id)"] = true
            shelf.increment("bonus", by: q.prize)
            shelf.increment("quests")
            for key in Array(shelf.keys) where
                (key.hasPrefix("quest-") && !key.hasPrefix("quest-" + day)) ||
                (key.hasPrefix("long-") && !key.hasPrefix("long-" + day)) {
                shelf[key] = nil
            }
        }
        celebrate(q.prize)
    }

    /// No day is given more than has passed of it: what was read before midnight is written for yesterday.
    func shares(_ amount: Int) -> (now: Int, eve: Int) {
        let now = min(amount, max(0, passed() - minutes))
        return (now, min(amount - now, max(0, 1440 - data.int("min-" + Day.shift(day, -1)))))
    }

    func log(_ amount: Int, book: Book? = nil, show: Bool = true, receipt: String? = nil) {
        refreshDay()
        if let receipt, data.str("timer-receipt") == receipt { return }
        let (now, eve) = shares(amount.bounded(1...600)), earned = now + eve, old = Day.shift(day, -1)
        guard earned > 0 else { notice = "لا يتسع يومك لدقائق أكثر مما مضى منه"; return }
        let hit = minutes < goal && minutes + now >= goal
        edit(totalsChanged: true) { shelf in
            if totals.minutes == 0 { shelf["ladder"] = true } // a new reader starts the ladder from its foot
            if eve > 0 {
                let was = shelf.int("min-" + old)
                shelf.add(minutes: eve, on: old, book: book)
                if was < goal && was + eve >= goal { shelf.increment("goals") }
            }
            if now > 0 { shelf.add(minutes: now, on: day, book: book) }
            shelf.recordSitting(seconds: earned * 60, on: day)
            if let receipt { shelf["timer-receipt"] = receipt }
            if let book {
                shelf.touch(book)
                shelf.increment("bs-" + book.id, by: earned * 60)
            }
            if hit { shelf.increment("goals") }
        }
        if show {
            harvest = Harvest(book: book, seconds: earned * 60, pages: 0, words: 0, earned: earned, goalHit: hit)
        }
        flush()
    }

    func beginReading(_ book: Book, readerID: UUID? = nil) {
        if sitting?.book.id == book.id && sitting?.readerID == readerID { return }
        if sitting != nil { endReading(show: false) }
        refreshDay()
        sitting = Sitting(book: book, readerID: readerID)
        markDayOpened(book)
    }

    private func markDayOpened(_ book: Book) {
        let key = "open-\(day)-\(book.id)"
        if data[key] == nil {
            edit { shelf in
                for k in Array(shelf.keys) where k.hasPrefix("open-") && !k.hasPrefix("open-" + day) {
                    shelf[k] = nil
                }
                shelf[key] = position(book)
            }
        }
    }

    func tick(_ book: Book) {
        guard var session = sitting, session.book.id == book.id else { return }
        session.seconds += 1
        if session.seconds.isMultiple(of: 60) { awardMinute(&session, seconds: 60) }
        sitting = session
    }

    private func awardMinute(_ session: inout Sitting, seconds: Int) {
        refreshDay()
        let book = session.book
        markDayOpened(book)
        let hit = minutes == goal - 1
        session.earned += 1
        if hit { session.goalHit = true }
        edit(totalsChanged: true) { shelf in
            if totals.minutes == 0 { shelf["ladder"] = true }
            shelf.add(minutes: 1, on: day, book: book)
            shelf.increment("bs-" + book.id, by: seconds)
            shelf.increment("wsec", by: seconds)
            if hit { shelf.increment("goals") }
        }
    }

    func turned(_ book: Book, page: Int, words: Int) {
        guard var session = sitting, session.book.id == book.id, session.seen.insert(page).inserted else { return }
        refreshDay()
        session.words += max(words, 0)
        sitting = session
        edit(totalsChanged: true) { shelf in
            shelf.increment("pg-" + day)
            shelf.increment("bp-" + book.id)
            shelf.increment("words", by: max(words, 0))
        }
    }

    func endReading(_ book: Book? = nil, show: Bool = true) {
        guard var session = sitting, book == nil || session.book.id == book?.id else { return }
        let tail = session.seconds % 60
        if session.seconds >= 60 {
            if tail >= 30 { awardMinute(&session, seconds: tail) }
            edit { $0.recordSitting(seconds: session.seconds, on: day) }
            if show {
                harvest = Harvest(book: session.book, seconds: session.seconds, pages: session.seen.count,
                                  words: session.words, earned: session.earned, goalHit: session.goalHit)
            }
        }
        sitting = nil
        flush()
    }
}

private extension Dictionary where Key == String, Value == Any {
    mutating func add(minutes: Int, on day: String, book: Book?) {
        self["min-" + day] = (int("min-" + day) + minutes).bounded(0...1440)
        if let b = book {
            if b.category > 0 { increment("cat-\(b.category)", by: minutes) }
            if b.century > 0 { increment("cen-\(b.century)", by: minutes) }
        }
    }

    mutating func recordSitting(seconds: Int, on day: String) {
        increment("sits")
        self["long-" + day] = Swift.max(int("long-" + day), seconds / 60)
        self["longest"] = Swift.max(int("longest"), seconds)
    }
}
