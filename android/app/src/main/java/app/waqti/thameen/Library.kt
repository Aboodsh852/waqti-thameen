package app.waqti.thameen


import android.app.Application
import android.net.Uri
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.compose.runtime.*
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.*
import java.io.*
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyStore
import java.time.LocalDate
import java.util.UUID
import javax.crypto.*
import javax.crypto.spec.GCMParameterSpec

const val API="https://waqti-thameen-api.abdallahshaqoor8.workers.dev/v1/"
const val CHANNEL="https://t.me/Waqti_th"
fun ar(n:Any)=n.toString().map { if(it in '0'..'9') '٠'+(it-'0') else it }.joinToString("")
/** أطول ما يُحفظ من نص المقتطف. */
const val QUOTE=2000
fun arr(a:JSONArray?)=List(a?.length()?:0){ a!!.getJSONObject(it) }
fun obj(vararg pairs:Pair<String,Any>)=JSONObject().apply { pairs.forEach { put(it.first,it.second) } }
data class Book(val id:String,val title:String,val author:String,val url:String="",val topic:String="",
                val cat:Int=0,val death:Int=0,val length:Int=0,val volumes:Int=1) {
    val sh get()=if(id.startsWith("sh-"))id.drop(3).toIntOrNull()?:0 else 0
    val pdf get()=id.startsWith("pdf-")
    val txt get()=id.startsWith("txt-")
    val local get()=pdf||txt
    val club get()=id.startsWith("club-")
    val own get()=id.startsWith("own-")
    val readable get()=sh>0||local
    fun json()=obj("id" to id,"title" to title,"author" to author,"url" to url,"topic" to topic,"len" to length)
    companion object {
        fun parse(j:JSONObject)=Book(j.getString("id"),j.getString("title"),j.optString("author"),j.optString("url"),j.optString("topic"),length=j.optInt("len"))
    }
}

class ServiceError(val code:String):IOException(code)
fun message(e:Throwable)=when((e as? ServiceError)?.code){
    "identifier"->"اكتب بريدًا صحيحًا أو رقم هاتف دوليًا يبدأ بـ +"
    "credentials"->"تحقق من بيانات الدخول وكلمة المرور"
    "session"->"انتهت الجلسة. سجّل الدخول مجددًا"
    "limit"->"طلبات كثيرة، حاول بعد عشر دقائق"
    "conflict"->"هناك نسخة أحدث. افتح حسابي لمراجعة المزامنة"
    "unavailable"->"تعذّر إنشاء الحساب. جرّب تسجيل الدخول"
    "invalid"->"تحقّق من طول النص والحقول المطلوبة"
    "date"->"موعد البداية غير صالح أو مضى"
    "pages"->"راجع الصفحات وعدد أيام القراءة"
    "started"->"الخطة الجارية ثابتة ولا يمكن إلغاؤها"
    "overlap"->"تتداخل هذه التواريخ مع خطة منشورة"
    "admin"->"هذه العملية مخصّصة للإدارة"
    "missing"->"هذه الصفحة غير موجودة في المكتبة الشاملة"
    "space"->"لا توجد مساحة كافية لحفظ هذا الملف"
    "size"->"تجاوزت السعة المسموحة"
    "file"->"لم أتمكن من فتح الملف. اختر PDF غير محمي أو نص UTF-8"
    "yours"->"انتهت أسئلتك اليوم. تتجدد غدًا"
    "join"->"انضم إلى المجلس أولًا"
    "early"->"لم يحن يوم هذا الورد بعد"
    "order"->"أتمّ الأوراد بترتيبها"
    "answered"->"أجاب القرّاء عن هذا السؤال، فلا يُغيَّر"
    "compose"->"لم نستطع صياغة السؤال. أعد المحاولة أو اكتبه بنفسك"
    "spent"->"انتهت حصة اليوم المشتركة بين القرّاء. تتجدد غدًا"
    "busy","full"->"الخادم مشغول الآن. حاول بعد قليل"
    "books"->"خدمة بحث المكتبة الشاملة لا تجيب الآن. حاول بعد قليل"
    "question"->"اكتب سؤالًا أوضح"
    "page"->"لا يوجد نص في هذه الصفحة"
    "words"->"في النص لفظ لا يليق بالمجلس. عدّله ثم أرسله"
    "links"->"لا تُنشر الروابط هنا. احذف الرابط ثم أرسل"
    "muted"->"أوقفت الإدارة كتابتك في المجلس. راسلنا إن رأيت في ذلك خطأ"
    "off"->"هذه الأداة تحتاج خادم الذكاء، وهو غير متاح الآن"
    else->"تعذّر الاتصال. تحقّق من الإنترنت وحاول مجددًا"
}

private fun connection(address:String)=(URL(address).openConnection() as HttpURLConnection).apply {
    connectTimeout=12000
    readTimeout=25000
    setRequestProperty("User-Agent","WaqtiThameen/2.5")
}
/** للاختبار وحده: خادم تمثيلي يجيب مكان الخادم الحقيقي. */
internal var rehearsal:((String)->JSONObject?)?=null
suspend fun request(path:String, body:JSONObject?=null, token:String="", wait:Int=25000)=rehearsal?.invoke(path)?:withContext(Dispatchers.IO) {
    val c=connection(if(path.startsWith("https://")) path else API+path)
    c.readTimeout=wait
    try {
        if(token.isNotEmpty()) {
            require(!path.contains("://"))
            c.instanceFollowRedirects=false
            c.setRequestProperty("Authorization","Bearer $token")
        }
        if(body!=null) {
            val bytes=body.toString().toByteArray()
            c.doOutput=true
            c.setFixedLengthStreamingMode(bytes.size)
            c.setRequestProperty("Content-Type","application/json")
            c.outputStream.use{ it.write(bytes) }
        }
        if(c.responseCode !in 200..299) throw ServiceError(runCatching {
            JSONObject(c.errorStream.bufferedReader().use{ it.readText() }).getString("error")
        }.getOrDefault("network"))
        JSONObject(c.inputStream.bufferedReader().use{it.readText()})
    } finally { c.disconnect() }
}
private class Vault(private val app:Application) {
    private val prefs=app.getSharedPreferences("vault",0)
    private val alias="waqti.session"
    private fun key():SecretKey {
        val store=KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        return store.getKey(alias,null) as? SecretKey ?: KeyGenerator.getInstance("AES","AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes("GCM").setEncryptionPaddings("NoPadding").build())
            generateKey()
        }
    }
    fun save(account:JSONObject?) {
        if(account==null){prefs.edit().remove("account").apply();return}
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE,key())
        prefs.edit().putString("account",Base64.encodeToString(cipher.iv+cipher.doFinal(account.toString().toByteArray()),Base64.NO_WRAP)).apply()
    }
    fun load()=runCatching {
        val bytes=Base64.decode(prefs.getString("account",null)?:return@runCatching null,Base64.NO_WRAP)
        val c=Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,bytes,0,12))
        JSONObject(String(c.doFinal(bytes,12,bytes.size-12)))
    }.getOrNull()
}

/** جلسة قراءة جارية داخل القارئ. */
@Stable class Sitting {
    var book by mutableStateOf<Book?>(null)
    var seconds by mutableIntStateOf(0)
    var pages by mutableIntStateOf(0)
    var words by mutableIntStateOf(0)
    var asleep by mutableStateOf(false)
    val seen=HashSet<Int>()
    fun begin(b:Book){book=b;seconds=0;pages=0;words=0;asleep=false;seen.clear()}
}
class Harvest(val book:Book?,val seconds:Int,val pages:Int,val words:Int,val grains:Int,val goalHit:Boolean)
/** التتابع كما يُرى في [at]، وهل دخله يوم السماح: واحد لكل سبعة أيام قراءة، فانقطاع يوم لا يهدم ما بُني. */
fun chain(days:Set<LocalDate>,at:LocalDate):Pair<Int,Boolean>{
    var d=if(at in days)at else at.minusDays(1)
    var run=0;var since=7;var grace=false
    while(run<5000){
        if(d in days){run++;since++}
        else if(since>=7&&d.minusDays(1) in days){since=0;grace=true}
        else break
        d=d.minusDays(1)
    }
    return run to grace
}

class Library(val app:Application):AndroidViewModel(app) {
    private val vault=Vault(app)
    private var account by mutableStateOf(vault.load())
    val token get()=account?.getString("token").orEmpty()
    val name get()=account?.getString("name")?:"قارئ"
    val owner get()=account?.getString("id")?:"guest"
    val logged get()=account!=null
    private val prefs get()=app.getSharedPreferences("shelf-$owner",0)
    private fun cached()=runCatching{JSONObject(prefs.getString("data","{}")!!)}.getOrDefault(JSONObject())
    var data by mutableStateOf(cached())
        private set
    private var version=prefs.getInt("version",0)
    private var changed=prefs.getBoolean("dirty",false)
    private val lock=Mutex()
    private var task:Job?=null
    private var writer:Job?=null
    var status by mutableStateOf("")
    var busy by mutableStateOf(false)
    var notice by mutableStateOf("")
    var conflict by mutableStateOf(false)
    var ready by mutableStateOf(Shamela.rows.isNotEmpty())
    var admin by mutableStateOf(false)

    // ---- مجلس القراءة
    private val club get()=app.getSharedPreferences("circle-$owner",0)
    var circle by mutableStateOf(runCatching{Circle(JSONObject(club.getString("j",null)!!))}.getOrNull())
    /** سألنا الخادم مرة على الأقل. */
    var circleKnown by mutableStateOf(false)
    val wards=mutableStateMapOf<Int,JSONObject>()
    var ward:Ward? by mutableStateOf(null)
    var gain by mutableIntStateOf(0)
    var gainTurn=0
        private set
    suspend fun loadCircle(){
        val who=token
        val j=if(who.isEmpty())request("selection") else request("majlis",token=who)
        if(who!=token)return
        showCircle(j)
    }
    fun showCircle(j:JSONObject){
        val c=j.takeIf{it.optJSONArray("days")!=null}?.let{Circle(it)}
        if(c?.id!=circle?.id)wards.clear()
        circle=c;circleKnown=true
        club.edit().apply{if(c==null)remove("j") else putString("j",j.toString())}.apply()
    }
    suspend fun finishWard(id:String,part:Int){
        earn(request("majlis/done",obj("id" to id,"part" to part),token).optInt("gained"))
        wards.remove(part);loadCircle()
    }
    /** نقاط المجلس حبّات في ساعتك أيضًا. */
    fun earn(n:Int){if(n>0){gain=n;gainTurn++;edit{put("bonus",optInt("bonus")+n)}}}
    fun quiet(block:suspend ()->Unit){viewModelScope.launch{try{block()}catch(e:CancellationException){throw e}catch(e:Exception){notice=message(e)}}}
    suspend fun fetchBook(id:String,b:Book,progress:(Float)->Unit)=withContext(Dispatchers.IO){
        val c=connection(API+"majlis/file?id=$id");val out=file(b);val tmp=File(out.path+".part")
        try{
            c.instanceFollowRedirects=false;c.readTimeout=60000;c.setRequestProperty("Authorization","Bearer $token")
            if(c.responseCode !in 200..299)throw ServiceError(runCatching{JSONObject(c.errorStream.bufferedReader().readText()).getString("error")}.getOrDefault("network"))
            val total=c.contentLengthLong.coerceAtLeast(1);var sum=0L
            c.inputStream.use{i->tmp.outputStream().use{o->val buf=ByteArray(32768);while(true){val n=i.read(buf);if(n<0)break;o.write(buf,0,n);sum+=n;ensureActive();val p=sum.toFloat()/total;withContext(Dispatchers.Main){progress(p.coerceAtMost(1f))}}}}
            if(sum<total&&total>1||!tmp.renameTo(out))throw IOException("cut")
        }finally{tmp.delete();c.disconnect()}
    }
    class Draft(private val file:File,private val name:String,private val pages:Int){operator fun component1()=file;operator fun component2()=name;operator fun component3()=pages}
    /** ملف اختارته الإدارة: يُنسخ ويُعدّ قبل الرفع. */
    suspend fun draft(uri:Uri):Draft=withContext(Dispatchers.IO){
        val r=app.contentResolver
        val name=r.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?:"كتاب"
        val pdf=r.getType(uri)=="application/pdf"||name.endsWith(".pdf",true)
        val f=File(app.cacheDir,"majlis."+if(pdf)"pdf" else "txt")
        copy(r.openInputStream(uri)?:throw ServiceError("file"),f,if(pdf)40*1024*1024 else 3000000)
        val pages=try{if(pdf)android.graphics.pdf.PdfRenderer(android.os.ParcelFileDescriptor.open(f,android.os.ParcelFileDescriptor.MODE_READ_ONLY)).use{it.pageCount} else split(f.readText()).size}catch(e:Exception){throw ServiceError("file")}
        Draft(f,name.substringBeforeLast('.'),pages)
    }
    suspend fun uploadBook(f:File,progress:(Float)->Unit):String=withContext(Dispatchers.IO){
        val kind=f.extension;val c=connection(API+"admin/file?kind=$kind")
        try{
            c.instanceFollowRedirects=false;c.readTimeout=90000;c.doOutput=true;c.setFixedLengthStreamingMode(f.length())
            c.setRequestProperty("Authorization","Bearer $token");c.setRequestProperty("Content-Type","application/octet-stream")
            var sum=0L
            f.inputStream().use{i->c.outputStream.use{o->val buf=ByteArray(32768);while(true){val n=i.read(buf);if(n<0)break;o.write(buf,0,n);sum+=n;val p=sum.toFloat()/f.length();withContext(Dispatchers.Main){progress(p)}}}}
            if(c.responseCode !in 200..299)throw ServiceError(runCatching{JSONObject(c.errorStream.bufferedReader().readText()).getString("error")}.getOrDefault("network"))
            val id=JSONObject(c.inputStream.bufferedReader().readText()).getString("id")
            f.copyTo(file(Book(id,"","")),true);f.delete()
            id
        }finally{c.disconnect()}
    }
    var day by mutableStateOf(LocalDate.now())
    val sitting=Sitting()
    var harvest by mutableStateOf<Harvest?>(null)

    // ---- الوقت
    fun int(key:String,default:Int=0)=data.optInt(key,default)
    fun str(key:String):String=data.optString(key)
    fun flag(key:String)=data.optBoolean(key)
    val goal get()=int("goal",20).coerceIn(5,180)
    val minutes get()=int("min-$day")
    fun minutesOn(d:LocalDate)=int("min-$d")
    fun pagesOn(d:LocalDate)=int("pg-$d")
    val week get()=(0L..6L).sumOf{minutesOn(day.minusDays(it))}
    private class Totals(val minutes:Int,val pages:Int,val days:Set<LocalDate>,val best:Int,val streak:Int,val grace:Boolean,val longest:Int)
    private val totals by derivedStateOf {
        var m=0;var p=0;var best=0
        val days=java.util.TreeSet<LocalDate>()
        data.keys().forEach{k->
            if(k.startsWith("min-")){
                val v=data.optInt(k);m+=v;if(v>best)best=v
                if(v>0)runCatching{days.add(LocalDate.parse(k.drop(4)))}
            } else if(k.startsWith("pg-"))p+=data.optInt(k)
        }
        val (run,grace)=chain(days,day)
        var longest=0;var cur=0;var prev:LocalDate?=null
        days.forEach{x->cur=if(prev?.plusDays(1)==x)cur+1 else 1;if(cur>longest)longest=cur;prev=x}
        Totals(m,p,days,best,run,grace,maxOf(longest,run))
    }
    val allMinutes get()=totals.minutes
    val allPages get()=totals.pages
    val readingDays get()=totals.days.size
    val bestDay get()=totals.best
    val streak get()=totals.streak
    /** التتابع اليوم، ثم في اليومين بعده إن لم يُقرأ فيهما. وبعدهما لا يبقى منه شيء. */
    val streaks get()=(0L..2L).map{chain(totals.days,day.plusDays(it)).first}
    val graceUsed get()=totals.grace
    val longestStreak get()=totals.longest
    /** الحبّة دقيقة قراءة، وتزيد بمهام اليوم. */
    val grains get()=allMinutes+int("bonus")

    // ---- الكتب
    private val custom by derivedStateOf{arr(data.optJSONArray("custom")).map(Book::parse)}
    private fun full(b:Book)=when{
        b.sh>0->Shamela.book(b.id)?:b
        b.local||b.club||b.own->b
        else->null // كتب المكتبات السابقة التي أُزيلت
    }
    val all get()=custom.mapNotNull{full(it)}.distinctBy{it.id}
    fun find(id:String):Book?=when{
        id.isBlank()->null
        id.startsWith("sh-")->Shamela.book(id)
        else->all.find{it.id==id}
    }
    fun saved(b:Book)=flag("saved-"+b.id)
    fun done(b:Book)=flag("done-"+b.id)
    val finished get()=all.count{done(it)}
    fun recent()=(listOf(str("last"))+str("recent").split(",")).distinct().mapNotNull{find(it)}
    /** الكتاب الذي توقّفت عنده ولم تختمه بعد. */
    val current get()=recent().firstOrNull{it.readable&&!done(it)}
    private fun JSONObject.add(b:Book) {
        val list=arr(optJSONArray("custom"))
        if(!b.club&&list.none{it.optString("id")==b.id})put("custom",JSONArray(list+b.json()))
    }
    private fun JSONObject.touch(b:Book){
        add(b);put("last",b.id)
        put("recent",(listOf(b.id)+optString("recent").split(",")).filter{it.isNotBlank()}.distinct().take(16).joinToString(","))
    }
    fun markers(b:Book)=str("marks-"+b.id).split(",").mapNotNull{it.toIntOrNull()}.sorted()
    fun toggleMark(b:Book,page:Int)=edit{
        val marks=markers(b)
        put("marks-"+b.id,(if(page in marks)marks-page else (marks+page).takeLast(100)).joinToString(","))
        add(b)
    }
    fun save(b:Book)=edit { add(b);put("saved-"+b.id,!optBoolean("saved-"+b.id)) }
    fun finish(b:Book,on:Boolean)=edit{add(b);put("done-"+b.id,on)}
    fun position(b:Book,p:Int,n:Int,spot:Spot?=null,vowels:Int=1)=edit{
        touch(b)
        put("pos-"+b.id,p)
        put("total-"+b.id,n)
        if(spot==null) remove("spot-"+b.id)
        else put("spot-"+b.id,obj("p" to p,"q" to spot.para,"at" to spot.at,"v" to vowels))
    }
    fun readerSpot(b:Book,page:Int,vowels:Int):Spot {
        val at=data.optJSONObject("spot-"+b.id)?.takeIf{it.optInt("p",-1)==page}
        return Spot(page,at?.optInt("q")?.coerceAtLeast(0)?:0,
            if(at?.optInt("v")==vowels) at.optInt("at").coerceAtLeast(0) else 0)
    }
    fun progress(b:Book)=int("total-"+b.id).let{if(it>0)(int("pos-"+b.id)+1f)/it else 0f}
    fun note(b:Book,n:String)=edit{ add(b); put("note-"+b.id,n) }
    /** متوسط ثواني الصفحة في هذا الكتاب من قراءتك أنت، وصفر ما لم تتوفّر صفحات كافية. */
    fun pace(b:Book)=int("bp-"+b.id).let{if(it>=4)int("bs-"+b.id)/it else 0}
    val speed get()=int("wsec").let{if(it>=180)(int("words")*60L/it).toInt() else 0}

    // ---- المقتطفات
    val quotes by derivedStateOf{arr(data.optJSONArray("quotes"))}
    /** المقتطفات مردودة إلى فقراتها: ما امتد عبر فقرات له جزء في كل واحدة. */
    val inked by derivedStateOf{quotes.flatMap(::shards)}
    fun quotesAt(b:Book,page:Int,para:Int)=inked.filter{it.optString("b")==b.id&&it.optInt("p")==page&&it.optInt("q")==para}
    fun addQuote(b:Book,page:Int,para:Int,place:String,text:String,colour:Int,from:Int=-1,to:Int=-1)=edit{
        add(b)
        val old=quotesAt(b,page,para).find{it.optInt("s",-1)==from&&it.optInt("e",-1)==to}
        val item=obj("i" to (old?.optString("i")?:UUID.randomUUID().toString().take(8)),"b" to b.id,"t" to b.title.take(90),"a" to b.author.take(60),
            "p" to page,"q" to para,"n" to place,"x" to text.take(QUOTE),"c" to colour,"s" to from,"e" to to,"d" to day.toString(),"k" to (old?.optString("k")?:""))
        put("quotes",JSONArray((listOf(item)+quotes.filter{it!==old}).take(500)))
        if(old==null)put("qt-$day",optInt("qt-$day")+1)
    }
    /** يظلّل ما حُدد كله. وما وقع بتمامه تحت التظليل الجديد بلا خاطرة مكتوبة يذوب فيه. */
    fun highlight(b:Book,p:Pick,colour:Int):Boolean{
        val parts=p.parts
        val f=parts.firstOrNull()?:return false
        val z=parts.last()
        val whole=parts.size==1&&f.text.length==p.pages.getValue(f.page).paras[f.para].text.trim().length
        val from=if(whole)-1 else f.from
        val to=if(whole)-1 else f.to
        val old=quotes.find{q->q.optString("b")==b.id&&shards(q).let{h->h.size==parts.size&&h.first().run{optInt("p")==f.page&&optInt("q")==f.para&&optInt("s",-1)==from&&(optInt("e",-1)==to||parts.size>1)}&&
            (parts.size==1||h.last().run{optInt("p")==z.page&&optInt("q")==z.para&&optInt("e",-1)==z.to})}}
        val under=quotes.filter{q->q!==old&&q.optString("b")==b.id&&q.optString("k").isBlank()&&shards(q).all(p::holds)}
        val text=p.text.take(QUOTE)
        if(old==null&&(quotes.size-under.size>=500||quotes.sumOf{it.optString("x").length}+text.length>300_000)){notice="امتلأ دفتر المقتطفات. احذف بعضها ثم ظلّل";return false}
        edit{
            add(b)
            val item=JSONObject(old?.toString()?:"{}").apply{
                put("i",old?.optString("i")?:UUID.randomUUID().toString().take(8));put("b",b.id);put("t",b.title.take(90));put("a",b.author.take(60))
                put("p",f.page);put("q",f.para);put("n",p.pages.getValue(f.page).place);put("x",text);put("c",colour);put("s",from);put("e",to);put("d",day.toString());put("k",old?.optString("k")?:"")
                if(parts.size>1)put("anchors",anchors(parts)) else remove("anchors")
            }
            put("quotes",JSONArray(listOf(item)+quotes.filter{it!==old&&it !in under}))
            if(old==null)put("qt-$day",optInt("qt-$day")+1)
        }
        notice=if(p.text.length>QUOTE)"حُفظ أول ${ar(QUOTE)} حرف في مقتطفاتك" else "حُفظ في مقتطفاتك"
        return true
    }
    /** كيف يُستعاد آخر ما حُذف، ما دامت رسالته ظاهرة. */
    var undo:(()->Unit)?=null
    fun dropQuote(id:String){
        val at=quotes.indexOfFirst{it.optString("i")==id};if(at<0)return
        val one=quotes[at];val who=owner
        edit{put("quotes",JSONArray(quotes.filter{it.optString("i")!=id}))}
        undo={if(who==owner&&quotes.none{it.optString("i")==id})edit{put("quotes",JSONArray(quotes.toMutableList().apply{add(at.coerceAtMost(size),one)}))}}
        notice="حُذف المقتطف"
    }
    fun thought(id:String,text:String)=edit{
        put("quotes",JSONArray(quotes.map{if(it.optString("i")==id)JSONObject(it.toString()).put("k",text.take(400)) else it}))
    }

    /** مقتطفات حان وقت مراجعتها، وتتباعد مواعيدها كلما رسخت. */
    fun due()=quotes.filter{(it.optString("rv").ifBlank{runCatching{LocalDate.parse(it.optString("d")).plusDays(1).toString()}.getOrDefault("")})<=day.toString()}.take(20)
    fun reviewed(id:String,kept:Boolean)=edit{
        val gaps=listOf(1L,3L,7L,16L,35L,90L)
        put("quotes",JSONArray(quotes.map{q->if(q.optString("i")!=id)q else JSONObject(q.toString()).apply{
            val level=if(kept)(optInt("rl")+1).coerceAtMost(5) else 0
            put("rl",level);put("rv",day.plusDays(gaps[level]).toString())
        }}))
        put("reviews",optInt("reviews")+1)
    }

    // ---- الكتب الورقية والرفوف الخاصة
    fun own(title:String,author:String,pages:Int):Book{
        val b=Book("own-"+UUID.randomUUID().toString().take(10),title,author,topic="كتاب ورقي",length=pages)
        edit{touch(b);if(pages>0)put("total-"+b.id,pages)}
        return b
    }
    /** الصفحة التي بلغتها في كتاب ورقي، وما زاد يُحسب من صفحات يومك. */
    fun reach(b:Book,page:Int)=edit{
        val total=if(b.length>0)b.length else maxOf(page,optInt("total-"+b.id))
        val now=page.coerceIn(1,total)
        val before=if(has("pos-"+b.id))optInt("pos-"+b.id)+1 else 0
        touch(b);put("pos-"+b.id,now-1);put("total-"+b.id,total)
        if(now>before){put("pg-$day",optInt("pg-$day")+(now-before).coerceAtMost(400));put("bp-"+b.id,optInt("bp-"+b.id)+now-before)}
        if(b.length>0&&now>=b.length)put("done-"+b.id,true)
    }
    class Rack(val name:String,val books:List<String>)
    val racks by derivedStateOf{arr(data.optJSONArray("racks")).map{r->Rack(r.optString("n"),r.optJSONArray("b")?.let{a->List(a.length()){a.getString(it)}}.orEmpty())}}
    fun rack(name:String,b:Book)=edit{
        add(b)
        val now=if(racks.any{it.name==name})racks else racks+Rack(name,emptyList())
        put("racks",JSONArray(now.take(30).map{r->obj("n" to r.name,"b" to JSONArray(if(r.name!=name)r.books else if(b.id in r.books)r.books-b.id else (r.books+b.id).takeLast(200)))}))
    }
    private fun racked(all:List<Rack>)=JSONArray(all.map{obj("n" to it.name,"b" to JSONArray(it.books))})
    fun dropRack(name:String){
        val at=racks.indexOfFirst{it.name==name};if(at<0)return
        val one=racks[at];val who=owner
        edit{put("racks",racked(racks.filter{it.name!=name}))}
        undo={if(who==owner&&racks.none{it.name==name})edit{put("racks",racked(racks.toMutableList().apply{add(at.coerceAtMost(size),one)}))}}
        notice="حُذف رف «$name»"
    }

    // ---- أسئلة الكتب: تبقى على الهاتف وحده
    private val askPrefs get()=app.getSharedPreferences("ask",0)
    /** بصمة الهاتف مجزّأة لا تُردّ إلى أصلها: تثبت مع إعادة التثبيت، فتبقى حصة اليوم واحدة. */
    val device by lazy{
        val id=android.provider.Settings.Secure.getString(app.contentResolver,android.provider.Settings.Secure.ANDROID_ID).orEmpty()
        if(id.length<8)askPrefs.getString("device",null)?:UUID.randomUUID().toString().also{askPrefs.edit().putString("device",it).apply()}
        else java.security.MessageDigest.getInstance("SHA-256").digest("waqti:$id".toByteArray()).joinToString(""){"%02x".format(java.util.Locale.ROOT,it)}.take(48)
    }
    /** حصة اليوم من الأسئلة وما بقي منها، كما يقولهما الخادم. */
    var asksCap by mutableIntStateOf(4)
    var asksLeft by mutableIntStateOf(4)
    private var counted = 0L
    private var countedDay = ""
    /** يوم الخادم يبدأ عند منتصف الليل في عمّان. */
    private fun serviceDay() = LocalDate.now(java.time.ZoneOffset.ofHours(3)).toString()
    suspend fun countAsks() {
        if (rehearsal != null) return
        val epoch = revision
        val dayKey = serviceDay()
        val now = System.currentTimeMillis()
        if (countedDay == dayKey && now - counted in 0..60000L) return
        val before = asksLeft
        val left = try {
            withContext(Dispatchers.IO) {
                val c = connection(ASK)
                try {
                    c.setRequestProperty("x-device",device)
                    JSONObject(c.inputStream.bufferedReader().use { it.readText() }).let { j -> asksCap = j.optInt("cap", asksCap).coerceIn(1, 10); j.getInt("left") }
                } finally { c.disconnect() }
            }
        } catch (e: CancellationException) { throw e } catch (_: Exception) { return }
        if (revision != epoch) return
        if (before == asksLeft) asksLeft = left.coerceAtLeast(0)
        countedDay = dayKey
        counted = now
    }
    var asks by mutableStateOf<List<JSONObject>>(emptyList())
        private set
    var hasLegacyAnswers by mutableStateOf(false)
        private set
    private val byQuestion by derivedStateOf { asks.associateBy { requestId(it.getJSONObject("q")) } }
    fun answerTo(id: String) = byQuestion[id]?.optJSONObject("r")
    private class Pending {
        val listeners = mutableSetOf<(JSONObject) -> Unit>()
        lateinit var result: Deferred<JSONObject>
    }
    private val active = mutableMapOf<String, Pending>()
    private val recentMisses = linkedMapOf<String, Pair<Long, JSONObject>>()
    private var revision = 0
    private var history: Job? = null
    private fun checkEpoch(epoch: Int) {
        if (epoch != revision) throw CancellationException("Changed study profile")
    }
    // Coalesce requests before any network work. Unsuccessful responses live only briefly in RAM.
    suspend fun askOnce(q: JSONObject, retry: Boolean = false, localApproved: Boolean = false, stage: (JSONObject) -> Unit): JSONObject {
        val epoch = revision
        val id = requestId(q)
        history?.join()
        checkEpoch(epoch)
        answerTo(id)?.let { return it }
        if (q.personalPrompt() && !localApproved) throw ServiceError("localConsent")
        val now = android.os.SystemClock.elapsedRealtime()
        recentMisses.entries.removeAll { now - it.value.first !in 0L..299999L }
        if (!retry) recentMisses[id]?.let { return it.second }
        val pending = active.getOrPut(id) {
            Pending().also { p ->
                p.result = viewModelScope.async(start = CoroutineStart.LAZY) {
                    try {
                        if (asksLeft == 0 && countedDay == serviceDay()) throw ServiceError("yours")
                        val result = Asker.ask(this@Library, q) { event ->
                            if (revision == epoch) p.listeners.toList().forEach { it(event) }
                        }
                        checkEpoch(epoch)
                        if (result.has("left")) {
                            asksLeft = result.optInt("left").coerceAtLeast(0)
                            countedDay = serviceDay()
                            counted = System.currentTimeMillis()
                        }
                        if (result.optBoolean("none") || result.optBoolean("plain")) {
                            if (recentMisses.size >= 8) recentMisses.remove(recentMisses.keys.first())
                            recentMisses[id] = android.os.SystemClock.elapsedRealtime() to result
                        } else keepAsk(id, q, result)
                        result
                    } catch (e: ServiceError) {
                        if (revision == epoch && e.code == "yours") { asksLeft = 0; countedDay = serviceDay() }
                        throw e
                    } finally { if (active[id] === p) active.remove(id) }
                }
            }
        }
        pending.listeners.add(stage)
        return try { pending.result.await().also { checkEpoch(epoch) } } finally { pending.listeners.remove(stage) }
    }
    fun keepAsk(id: String, q: JSONObject, r: JSONObject) {
        asks = (listOf(obj("i" to id, "q" to q, "r" to r, "d" to day.toString())) + asks.filter { it.optString("i") != id }).take(60)
        recentMisses.remove(id)
        saveAsks()
    }
    private fun clearStudy() {
        revision++
        history?.cancel(); history = null
        val old = active.values.toList()
        active.clear()
        old.forEach { it.result.cancel(); it.listeners.clear() }
        asks = emptyList(); recentMisses.clear(); hasLegacyAnswers = false
    }
    fun forgetAsks() {
        clearStudy()
        saveAsks(erase = true)
    }
    private fun loadAnswers(includeLegacy: Boolean = false) {
        val epoch = revision
        val archive = AnswerArchive(app,owner)
        history = viewModelScope.launch {
            try {
                val (saved,legacy) = withContext(studyDisk) {
                    (if (includeLegacy) archive.importOld() else archive.load()) to archive.legacyAvailable()
                }
                if (epoch == revision) {
                    asks = (asks + saved).distinctBy { it.optString("i") }.take(60)
                    hasLegacyAnswers = legacy
                    if (includeLegacy) notice = "أُضيفت الإجابات إلى هذا الملف الشخصي"
                }
            } catch (e: CancellationException) { throw e }
              catch (_: Exception) { if (revision == epoch) notice = "تعذّرت قراءة سجلّ الأسئلة على الجهاز" }
        }
    }
    fun importAnswers() { if (hasLegacyAnswers && history?.isActive != true) loadAnswers(includeLegacy = true) }
    private fun saveAsks(erase: Boolean = false) {
        val epoch = revision
        val archive = AnswerArchive(app, owner)
        val snapshot = asks
        viewModelScope.launch(studyDisk + NonCancellable) {
            runCatching { if (erase) archive.erase() else archive.save(snapshot) }.onFailure {
                withContext(Dispatchers.Main) { if (epoch == revision) notice = "تعذّر حفظ تغييرات سجلّ الأسئلة" }
            }
        }
    }

    // ---- النسخة الاحتياطية
    fun export()=obj("app" to "waqti","at" to day.toString(),"data" to data).toString()
    fun restore(text:String){
        val j=JSONObject(text);if(j.optString("app")!="waqti")throw ServiceError("file")
        data=j.getJSONObject("data");changed=true;persist(true);if(logged)schedule()
    }

    // ---- خطة الختم
    class Plan(val start:LocalDate,val to:Int,val days:Int)
    fun plan(b:Book)=data.optJSONObject("plan-"+b.id)?.let{
        runCatching{Plan(LocalDate.parse(it.getString("s")),it.getInt("t"),it.getInt("d"))}.getOrNull()
    }
    fun setPlan(b:Book,days:Int,total:Int)=edit{
        touch(b);put("total-"+b.id,total)
        put("plan-"+b.id,obj("s" to day.toString(),"t" to total-1,"d" to days))
        put("open-$day-"+b.id,optInt("pos-"+b.id))
    }
    fun dropPlan(b:Book)=edit{remove("plan-"+b.id)}
    fun opened(b:Book)=data.optInt("open-$day-"+b.id,int("pos-"+b.id))
    /** آخر صفحة ينبغي بلوغها اليوم، محسوبة مما بقي فعلًا لا من جدول جامد. */
    fun target(b:Book):Int?{
        val p=plan(b)?:return null
        val pos=opened(b)
        val left=(p.days-(day.toEpochDay()-p.start.toEpochDay())).coerceAtLeast(1)
        return (pos+Math.ceil((p.to-pos).coerceAtLeast(0)/left.toDouble()).toInt()).coerceAtMost(p.to)
    }

    private fun persist(now:Boolean=false) {
        val p=prefs;val snap=data;val v=version;val c=changed
        fun write(){p.edit().putString("data",snap.toString()).putInt("version",v).putBoolean("dirty",c).apply();Widget.keep(app,this)}
        writer?.cancel()
        if(now)write()
        else writer=viewModelScope.launch{delay(500);withContext(NonCancellable+Dispatchers.Default){write()}}
    }
    fun flush(){persist(true);Widget.refresh(app,this)}
    private fun edit(action:JSONObject.()->Unit) {
        // نسخة سطحية سريعة: القيم المتداخلة لا تُعدَّل في مكانها أبدًا.
        val copy=JSONObject();data.keys().forEach{copy.put(it,data.get(it))}
        data=copy.apply(action)
        changed=true
        persist()
        if(logged) schedule()
    }
    fun set(key:String,value:Any)=edit { put(key,value) }
    // ---- ميول القارئ
    val taste get()=Taste.of(data)
    /** بعد الدخول: لم يُسأل صاحب هذا الحساب من قبل، فتُفتح له الأسئلة مرة واحدة. */
    var curious by mutableStateOf(false)
    fun tell(t:Taste)=edit { put("taste-likes",t.likes.sorted().joinToString(","));put("taste-reader",t.reader);put("taste-span",t.span);put("taste-asked",true) }
    fun dressClock(kind: Int, sand: Int): Boolean {
        if (kind !in glasses.indices || sand !in sands.indices || !owns("g$kind") || !owns("s$sand")) return false
        edit { put("glass", kind); put("readingSand", sand) }
        return true
    }
    fun applyPaper(values: Map<String, Int>) = edit { values.forEach { (key, value) -> put(key, value) } }
    private fun JSONObject.count(m:Int,b:Book?){
        if(allMinutes==0)put("ladder",true) // قارئ جديد: يبدأ السلّم من أوله
        put("min-$day",(optInt("min-$day")+m).coerceAtMost(1440))
        tally(m,b)
    }
    private fun JSONObject.tally(m:Int,b:Book?){
        if(b!=null){
            if(b.cat>0)put("cat-${b.cat}",optInt("cat-${b.cat}")+m)
            if(b.death>0)century(b.death).let{put("cen-$it",optInt("cen-$it")+m)}
        }
    }
    /** كم دقيقة مضت من هذا اليوم. تُبدَّل في الاختبارات وحدها. */
    var passed:()->Int={java.time.LocalTime.now().let{it.hour*60+it.minute}}
    /** لا يُحسب لليوم أكثر مما مضى منه: ما قرئ قبل منتصف الليل يُكتب لأمس، ولا يبلغ يوم فوق ساعاته. */
    fun shares(m:Int,day:LocalDate=LocalDate.now()):Pair<Int,Int>{
        val today=minOf(m,(passed()-int("min-$day")).coerceAtLeast(0))
        return today to minOf(m-today,(1440-int("min-${day.minusDays(1)}")).coerceAtLeast(0))
    }
    fun log(minutes:Int,book:Book?=null,show:Boolean=true) {
        day=LocalDate.now()
        val (now,eve)=shares(minutes.coerceIn(1,600))
        val m=now+eve
        if(m==0){notice="لا يتسع يومك لدقائق أكثر مما مضى منه";return}
        val before=this.minutes
        val old=day.minusDays(1)
        edit {
            if(eve>0){if(allMinutes==0)put("ladder",true);val was=optInt("min-$old");put("min-$old",was+eve);if(was<goal&&was+eve>=goal)put("goals",optInt("goals")+1);tally(eve,book)}
            if(now>0)count(now,book)
            put("sits",optInt("sits")+1)
            if(m>optInt("long-$day"))put("long-$day",m)
            if(m*60>optInt("longest"))put("longest",m*60)
            if(book!=null){touch(book);put("bs-"+book.id,optInt("bs-"+book.id)+m*60)}
            if(before<goal&&before+now>=goal)put("goals",optInt("goals")+1)
        }
        if(show)harvest=Harvest(book,m*60,0,0,m,before<goal&&before+now>=goal)
        flush()
    }

    // ---- الجلسة داخل القارئ
    private var carry=0
    private var pulse=-1L
    private var spare=0L
    /** نبضة القارئ: يُحسب الزمن الذي مضى فعلًا، لا عدد النبضات. وما انقطع أكثر من ثانيتين كان فيه الهاتف نائمًا أو القارئ بعيدًا. */
    fun beat(now:Long=android.os.SystemClock.elapsedRealtime()){
        val gone=if(pulse<0)1000L else now-pulse
        pulse=now;Bell.reading=now
        spare+=if(gone in 900L..2000L)gone else 1000L
        while(spare>=1000L){spare-=1000L;tick()}
    }
    fun hush(){pulse=-1L}
    private var earned=0
    private var goalHit=false
    fun sit(b:Book){
        if(sitting.book?.id==b.id)return
        rise();harvest=null
        sitting.begin(b);carry=0;earned=0;goalHit=false
        day=LocalDate.now()
        if(!data.has("open-$day-"+b.id))edit{
            keys().asSequence().filter{it.startsWith("open-")&&!it.startsWith("open-$day")}.toList().forEach{remove(it)}
            put("open-$day-"+b.id,optInt("pos-"+b.id))
        }
    }
    fun tick(){
        val b=sitting.book?:return
        sitting.seconds++;carry++
        if(carry>=60)minute(b,60)
    }
    private fun minute(b:Book,seconds:Int){
        carry=0;earned++;day=LocalDate.now()
        val before=minutes
        edit{
            count(1,b);put("bs-"+b.id,optInt("bs-"+b.id)+seconds);put("wsec",optInt("wsec")+seconds)
            if(before==goal-1)put("goals",optInt("goals")+1)
        }
        if(before==goal-1)goalHit=true
    }
    /** تُحسب الصفحة مرة في الجلسة، وبعد أن تمكث عندها زمنًا يليق بقراءتها. */
    fun turned(b:Book,page:Int,words:Int){
        if(sitting.book?.id!=b.id||!sitting.seen.add(page))return
        sitting.pages++;sitting.words+=words
        edit{put("pg-$day",optInt("pg-$day")+1);put("bp-"+b.id,optInt("bp-"+b.id)+1);put("words",optInt("words")+words)}
    }
    fun rise(only:Book?=null){
        val s=sitting;val b=s.book?:return
        if(only!=null&&only.id!=b.id)return
        if(carry>=30&&s.seconds>=60)minute(b,carry)
        if(s.seconds>=60){
            edit{
                if(s.seconds>optInt("longest"))put("longest",s.seconds)
                put("sits",optInt("sits")+1)
                if(s.seconds/60>optInt("long-$day"))put("long-$day",s.seconds/60)
            }
            harvest=Harvest(b,s.seconds,s.pages,s.words,earned,goalHit)
        }
        s.book=null;carry=0
        flush()
    }
    private var fresh=false
    /** ساعات ورمال فُتحت ولم يرها القارئ بعد. */
    var won by mutableStateOf<List<Prize>>(emptyList())
    /** يكتب ما استحقه القارئ فلا يُغلق بعدها. وأول مرة يحفظ له ما كان مفتوحًا بالسلّم القديم. */
    fun settle(){
        // نسخة الخادم تُجلب أولًا: كتابة قبلها تصنع تعارضًا لا سبب له
        if(allMinutes==0||logged&&!fresh&&!changed)return
        if(!flag("ladder")){val old=kept();edit{put("ladder",true);old.forEach{put("own-$it",true)}}}
        val f=feats
        val new=prizes.filter{it.amount>0&&!flag("own-"+it.key)&&it.met(f)}
        if(new.isEmpty())return
        edit{new.forEach{put("own-"+it.key,true)}}
        won=won+new
    }
    fun claim(i:Int,prize:Int)=edit{
        put("quest-$day-$i",true);put("bonus",optInt("bonus")+prize);put("quests",optInt("quests")+1)
        keys().asSequence().filter{(it.startsWith("quest-")&&!it.startsWith("quest-$day"))||(it.startsWith("long-")&&it!="long-$day")}
            .toList().forEach{remove(it)}
    }

    init {
        Art.open(app)
        viewModelScope.launch{withContext(Dispatchers.IO){Shamela.prepare(app)};ready=true}
        loadAnswers()
        refresh()
    }
    private var lastRefresh=0L
    fun refresh(){
        day=LocalDate.now()
        if(logged)schedule()
        if(System.currentTimeMillis()-lastRefresh>60000) {
            lastRefresh=System.currentTimeMillis()
            viewModelScope.launch {
                runCatching{loadCircle()}
                role()
            }
        }
    }
    suspend fun role(){
        val who=token
        if(who.isNotEmpty()) runCatching{request("role",token=who)}.onSuccess{
            if(who==token)admin=it.optBoolean("admin")
        }
    }
    private fun schedule(){
        task?.cancel()
        task=viewModelScope.launch { delay(2500);sync() }
    }
    suspend fun sync(useCloud:Boolean=false) = lock.withLock {
        if(!logged) return@withLock
        val who=token
        status="جارٍ المزامنة…"
        try {
            if(useCloud||!changed) {
                val remote=request("shelf",token=who)
                if(who!=token)return@withLock
                if(!changed||useCloud) {
                    version=remote.getInt("version")
                    data=remote.getJSONObject("data")
                    changed=false
                }
            }
            if(changed) {
                val snapshot=data
                val out=withContext(NonCancellable){request("shelf",obj("version" to version,"data" to snapshot),who)}
                if(who!=token)return@withLock
                version=out.getInt("version")
                changed=data!==snapshot
            }
            conflict=false; persist(true)
            status=if(changed)"بانتظار المزامنة" else "مكتبتك متزامنة"
            if(!fresh){fresh=true;settle();arrive()}
        } catch(e:IOException){
            if(who==token){status=message(e);conflict=(e as? ServiceError)?.code=="conflict"}
        }
    }
    fun runTask(block:suspend ()->Unit) {
        if(busy)return
        viewModelScope.launch {
            busy=true
            try { block() } catch(e:Exception) {if(e !is CancellationException)notice=message(e)}
            finally { busy=false }
        }
    }
    private fun switch(to:JSONObject?, deleting: Boolean = false) {
        task?.cancel()
        val oldClock = Focus(app, owner)
        if (deleting) oldClock.erase() else { oldClock.pause(); Bell.quiet(app) }
        if (deleting) forgetAsks() else clearStudy()
        vault.save(to);account=to;admin=false
        data=cached();version=prefs.getInt("version",0);changed=prefs.getBoolean("dirty",false)
        loadAnswers()
        status="";conflict=false;fresh=false;won=emptyList();undo=null;arrival=null;curious=false
        wards.clear();ward=null;circleKnown=false
        circle=runCatching{Circle(JSONObject(club.getString("j",null)!!))}.getOrNull()
        Widget.refresh(app,this) // كتاب الحساب السابق لا يبقى في الأداة ولا في التذكير
    }
    suspend fun auth(path:String,input:JSONObject) {
        val session=request(path,input)
        persist(true)
        switch(session)
        prefs.edit().putBoolean("adopt",true).apply()
        role()
        runCatching{loadCircle()}
        sync()
    }

    // ---- من قرأ بلا حساب ثم دخل
    /** ما قرأه على هذا الهاتف بلا حساب، حين يكون في حسابه قراءة أخرى فيُسأل عن جمعهما. */
    var arrival by mutableStateOf<JSONObject?>(null)
        private set
    private val guest get()=app.getSharedPreferences("shelf-guest",0)
    private fun guestShelf()=runCatching{JSONObject(guest.getString("data","{}")!!)}.getOrDefault(JSONObject())
    private var newcomer=false
    /** عند أول مزامنة تتم وصلت نسخة الحساب، فيُعرف أهو جديد أم فيه قراءة. ومن دخل قبل هذا الإصدار وبقيت قراءته على الهاتف يُسأل عنها أيضًا. */
    private fun arrive(){
        newcomer=prefs.getBoolean("adopt",false)
        prefs.edit().remove("adopt").apply()
        val g=guestShelf()
        when{
            !hasReading(g)->if(newcomer)welcome(Taste.of(g))
            !hasReading(data)->{adopt();notice="انتقلت قراءتك السابقة إلى حسابك"}
            prefs.getString("apart","")!=trace(g)->arrival=g
            newcomer->welcome(Taste())
        }
    }
    fun adopt(){
        val g=guestShelf();arrival=null
        val all=joined(data,g)
        edit{keys().asSequence().toList().forEach{remove(it)};all.keys().forEach{put(it,all.get(it))}}
        flush()
        // الكتب التي أضافها من جهازه تلحق به، ثم لا يبقى لمن يقرأ بلا حساب إلا إعدادات الصفحة، فلا تُجمع القراءة مرتين
        File(app.filesDir,"guest").listFiles()?.forEach{f->File(libraryDir,f.name).let{if(!it.exists())f.renameTo(it)}}
        guest.edit().putString("data",emptied(g).toString()).apply()
        if(newcomer)welcome(Taste())
    }
    fun keepApart(){prefs.edit().putString("apart",trace(guestShelf())).apply();arrival=null;if(newcomer)welcome(Taste())}
    /** ما أجاب به قبل الدخول يُحفظ في حسابه، ومن لم يُجب يُسأل مرة. */
    fun welcome(said:Taste){ if(taste.told||flag("taste-asked"))return; if(said.told)tell(said) else curious=true }
    suspend fun leave(password:String?=null) {
        if(password!=null) {
            request("delete",obj("password" to password),token)
            prefs.edit().clear().apply()
            libraryDir.deleteRecursively()
        } else {
            persist(true)
            sync()
            runCatching{request("logout",JSONObject(),token)}
        }
        switch(null, deleting = password != null)
    }
    val libraryDir get()= File(app.filesDir,owner).apply { mkdirs() }
    fun file(b:Book):File {
        require(Regex("[a-zA-Z0-9_-]+").matches(b.id))
        return File(libraryDir,b.id)
    }
    private fun copy(input:InputStream, out:File,limit:Int) {
        val tmp=File.createTempFile("book","part",out.parentFile)
        try {
            input.use { src -> tmp.outputStream().use { target ->
                val buf=ByteArray(16384); var sum=0
                while(true){
                    val n=src.read(buf);if(n<0)break
                    sum+=n;if(sum>limit)throw ServiceError("size")
                    target.write(buf,0,n)
                }
            }}
            if(tmp.length()==0L||!tmp.renameTo(out))throw ServiceError("file")
        } finally {tmp.delete()}
    }
    suspend fun import(uri:Uri):Book {
        val book=withContext(Dispatchers.IO) {
            val r=app.contentResolver
            val title=r.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?:"كتابي"
            val pdf=r.getType(uri)=="application/pdf"||title.endsWith(".pdf",true)
            val b=Book((if(pdf)"pdf-" else "txt-")+UUID.randomUUID(),title.substringBeforeLast('.').take(140),"من جهازي")
            copy(r.openInputStream(uri)?:throw ServiceError("file"),file(b),if(pdf)60000000 else 3000000)
            b
        }
        save(book);return book
    }
    fun content(b:Book):File=file(b).also{if(!it.exists())throw ServiceError("file")}
}
