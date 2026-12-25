import Foundation
import Security

struct Fault: LocalizedError {
    let code: String
    init(_ code: String) { self.code = code }

    var errorDescription: String? {
        switch code {
        case "identifier": return "اكتب بريدًا صحيحًا أو رقم هاتف دوليًا يبدأ بـ +"
        case "credentials": return "تحقق من بيانات الدخول وكلمة المرور."
        case "session": return "انتهت الجلسة. سجّل الدخول مجددًا."
        case "keychain": return "تعذّر الوصول إلى بيانات الجلسة. افتح قفل الجهاز وأعد المحاولة."
        case "limit": return "طلبات كثيرة. حاول بعد عشر دقائق."
        case "conflict": return "توجد نسخة أحدث. افتح «حسابي» لمراجعة المزامنة."
        case "unavailable": return "تعذّر إنشاء الحساب. جرّب تسجيل الدخول."
        case "invalid": return "راجع الحقول المطلوبة وطول النص."
        case "date": return "اختر تاريخ بداية صالحًا."
        case "pages": return "راجع أرقام الصفحات وعدد أيام القراءة."
        case "started": return "بدأت الخطة وتعذّر إلغاؤها."
        case "overlap": return "تتداخل هذه التواريخ مع خطة منشورة."
        case "admin": return "هذه العملية مخصّصة للإدارة."
        case "owner": return "انقل صلاحية الإدارة قبل حذف الحساب."
        case "missing": return "هذه الصفحة غير متاحة في المكتبة الشاملة."
        case "space": return "لا توجد مساحة كافية لحفظ هذا الملف."
        case "size": return "تجاوزت السعة المسموحة للملف أو النص."
        case "shelfSize": return "تجاوزت المكتبة سعة المزامنة. بياناتك ما زالت محفوظة على جهازك. صدّر نسخة احتياطية قبل تقليصها."
        case "file": return "تعذّرت قراءة الملف. اختر ملف PDF غير محمي أو نصًا بترميز UTF-8."
        case "alreadyLinked": return "لهذا الكتاب ملف على الجهاز بالفعل. افتح الكتاب مجددًا للمتابعة."
        case "backup": return "هذه النسخة الاحتياطية فارغة أو غير صالحة لوقتي ثمين."
        case "shelfFormat": return "تعذّر التحقق من محتوى المكتبة. أبقينا بيانات الجهاز كما هي."
        case "offline": return "الصفحة غير محفوظة على هذا الجهاز."
        case "localConsent": return "لم نرسل نصّ الملف. افتح السؤال من الصفحة وراجع النص قبل الإرسال."
        case "yours": return "استخدمت حصّة أسئلتك اليوم. تتجدد غدًا."
        case "join": return "انضم إلى المجلس أولًا."
        case "early": return "لم يحن يوم هذا الورد بعد."
        case "order": return "أتمّ الأوراد بترتيبها."
        case "answered": return "أجاب القرّاء عن هذا السؤال، فلا يُغيَّر."
        case "compose": return "تعذّرت صياغة السؤال. أعد المحاولة أو اكتبه بنفسك."
        case "spent": return "انتهت الحصة المشتركة اليوم. تتجدد غدًا."
        case "busy", "full": return "الخادم مشغول الآن. حاول بعد قليل."
        case "books": return "خدمة بحث المكتبة الشاملة غير متاحة الآن."
        case "question": return "اكتب سؤالك بتفصيل أكبر."
        case "page": return "لم نعثر على نص في هذه الصفحة."
        case "words": return "في النص لفظ لا يليق بالمجلس. عدّله ثم أرسله."
        case "links": return "لا تُنشر الروابط هنا. احذف الرابط ثم أرسل."
        case "muted": return "أوقفت الإدارة كتابتك في المجلس. راسلنا إن رأيت في ذلك خطأ."
        case "off": return "خدمة الذكاء غير متاحة الآن. حاول لاحقًا."
        case "updated": return "تغيّرت البيانات أثناء المزامنة. حُفظت التغييرات المحلية."
        default: return "تعذّر الاتصال. تحقّق من الإنترنت وحاول مجددًا."
        }
    }
}

func problem(_ error: Error) -> String {
    if let fault = error as? Fault { return fault.localizedDescription }
    if let error = error as? CocoaError, error.code == .fileWriteOutOfSpace { return Fault("space").localizedDescription }
    if error is CancellationError || (error as? URLError)?.code == .cancelled { return "" }
    return Fault("network").localizedDescription
}

enum Credentials {
    private static let deviceQuery: JSON = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.waqti.thameen",
        kSecAttrAccount as String: "device"
    ]

    static func device() -> String? {
        var q = deviceQuery
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func keep(device id: String) {
        guard device() != id else { return }
        SecItemDelete(deviceQuery as CFDictionary)
        let item = deviceQuery.merging([
            kSecValueData as String: Data(id.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]) { _, new in new }
        SecItemAdd(item as CFDictionary, nil)
    }

    private static let query: JSON = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.waqti.thameen",
        kSecAttrAccount as String: "session"
    ]

    static func read() -> JSON {
        var q = query
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let j = try? JSON.decode(data),
              j.str("id").fileKey, !j.str("token").isEmpty else { return [:] }
        return j
    }

    static func save(_ session: JSON) throws {
        if session.isEmpty {
            let result = SecItemDelete(query as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else { throw Fault("keychain") }
            return
        }
        guard session.str("id").fileKey, session.str("id") != "guest", !session.str("token").isEmpty else {
            throw Fault("session")
        }
        let attributes: JSON = [
            kSecValueData as String: try session.encoded(),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let result = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if result == errSecItemNotFound {
            let item = query.merging(attributes) { _, new in new }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Fault("keychain") }
        } else if result != errSecSuccess {
            throw Fault("keychain")
        }
    }
}

// Never forward a reader's bearer token, device ID or uploaded document on a redirect.
final class TransportDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        let publicRedirect = task.originalRequest?.url?.host == "shamela.ws"
            && request.url?.scheme == "https" && request.url?.host == "shamela.ws"
        completionHandler(publicRedirect ? request : nil)
    }
}

enum Web {
    static let api = "https://waqti-thameen-api.abdallahshaqoor8.workers.dev/v1/"
    static let ask = "https://waqti-thameen-ask.abdallahshaqoor8.workers.dev/v1/ask"
    static let flag = "https://waqti-thameen-ask.abdallahshaqoor8.workers.dev/v1/flag"
    static let shamela = "https://shamela.ws/"
    static let channel = "https://t.me/Waqti_th"
    /// The public pages: privacy, terms, support, and deleting an account.
    static let pages = "https://waqti.alerteqaa.org/"

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 3
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForResource = 180
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config, delegate: TransportDelegate(), delegateQueue: nil)
    }()

    #if DEBUG
    static var isSampleRun: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["WAQTI_OFFLINE_TESTS"] == "1" ||
            environment["XCTestConfigurationFilePath"] != nil ||
            environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }
    #endif

    static func request(_ address: String, token: String = "", timeout: TimeInterval = 25) throws -> URLRequest {
        #if DEBUG
        guard !isSampleRun else { throw Fault("offline") }
        #endif
        guard let url = URL(string: address), url.scheme == "https",
              address.hasPrefix(api) || address.hasPrefix(shamela) || address == ask || address == flag else { throw Fault("invalid") }
        var r = URLRequest(url: url, timeoutInterval: timeout)
        r.setValue("WaqtiThameen/2.7 (iOS reading app)", forHTTPHeaderField: "User-Agent")
        if !token.isEmpty {
            guard address.hasPrefix(api) else { throw Fault("invalid") }
            r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        return r
    }

    static func check(_ response: URLResponse, _ data: Data? = nil) throws {
        guard let http = response as? HTTPURLResponse else { throw Fault("network") }
        if (200...299).contains(http.statusCode) { return }
        let fallback = http.statusCode == 404 ? "missing" : http.statusCode == 413 ? "size" : "network"
        if let data, let j = try? JSON.decode(data) { throw Fault(j.str("error", fallback)) }
        throw Fault(fallback)
    }

    static func call(_ path: String, _ body: JSON? = nil, token: String = "", timeout: TimeInterval = 25) async throws -> JSON {
        var r = try request(api + path, token: token, timeout: timeout)
        if let body {
            r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let payload = try body.encoded()
            if path == "shelf", payload.count > 1_000_000 { throw Fault("shelfSize") }
            r.httpBody = payload
        }
        let (data, response) = try await session.data(for: r)
        try check(response, data)
        try Task.checkCancellation()
        return try JSON.decode(data)
    }

    static func library(_ path: String, form: String? = nil) async throws -> String {
        var r = try request(shamela + path)
        r.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        if let form {
            r.httpMethod = "POST"
            r.httpBody = Data(form.utf8)
            r.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: r)
        try check(response, data)
        try Task.checkCancellation()
        guard data.count <= 20_000_000, let text = String(data: data, encoding: .utf8) else { throw Fault("books") }
        return text
    }
}
