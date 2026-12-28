// «ركوة ومحبرة»: what the apps show of the café and its library. Change a fact here and push: every phone has it within hours, without a new release.
//   books   the number of books once it is counted (0 = «آلاف»)
//   closed  a reason such as «مغلق اليوم للصيانة»: it takes the place of the hours until it is emptied
//   hours   1 = Monday … 7 = Sunday, minutes after midnight in Irbid; a day that is left out is closed
// The apps carry the same facts for the first opening (android assets/rakwa.json, ios Content/rakwa.json). Raise «v» only when those files are replaced too.
export const RAKWA = {
  "v": 1,
  "line": "مقهى ومكتبة في إربد",
  "about": "بيئة هادئة للقراءة والدراسة بصحبة آلاف العناوين، ومعها مشروبات ساخنة وباردة ومأكولات خفيفة. افتتحتها جمعية الارتقاء الخيرية عام ٢٠٢٠، ومنها انطلقت مبادرة «وقتي ثمين».",
  "since": 2020,
  "books": 0,
  "hours": { "1": [810, 1440], "2": [810, 1440], "4": [810, 1440], "5": [1050, 1440], "6": [810, 1440], "7": [810, 1440] },
  "women": 3,
  "womenLine": "للنساء، من الصباح حتى المساء",
  "note": "تتغيّر المواعيد في رمضان والأعياد، فاتصل قبل زيارتك.",
  "closed": "",
  "city": "إربد",
  "place": "شمال دوار البياضة، بجانب دائرة الأشغال",
  "plus": "HVM8+9J",
  "map": "https://www.google.com/maps/search/?api=1&query=32.5833788%2C35.8665162&query_place_id=ChIJLWI6JJd1HBURjTT6UYuHfBI",
  "phone": "+962791896162",
  "facebook": "https://www.facebook.com/RMCAFEJO/",
  "instagram": "https://www.instagram.com/rmcafejo/",
  "film": "https://www.youtube.com/watch?v=7WAuogJoE-8",
  "photos": [
    ["hall", "قاعة الكتب", "آلاف العناوين المتنوعة بين جنبات المقهى"],
    ["table", "طاولات القراءة", "تحيط بها الرفوف من كل جانب"],
    ["circle", "مجلس اللقاءات", "محاضرات ومجالس قراءة بين الكتب"],
    ["bar", "ركن القهوة", "مشروبات ساخنة وباردة ومأكولات خفيفة"],
    ["lounge", "ركن الجلوس", "جلسات هادئة في أجواء دراسية"],
    ["desks", "مكاتب الدراسة", "خدمات مكتبية وحاسوبية"],
    ["spines", "من الرفوف", "«كنوز رياض الصالحين» بين المجلدات"],
    ["counter", "الاستقبال", "طاولة الاستقبال وعليها الشعار"]
  ]
}
