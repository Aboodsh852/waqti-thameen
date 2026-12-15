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
fun arr(a:JSONArray?)=List(a?.length()?:0){ a!!.getJSONObject(it) }
fun obj(vararg pairs:Pair<String,Any>)=JSONObject().apply { pairs.forEach { put(it.first,it.second) } }
data class Book(val id:String,val title:String,val author:String,val pages:List<String> = emptyList(),val url:String="",val topic:String="") {
    val pdf get()=id.startsWith("pdf-")||id.matches(hindawi)||id.matches(aco)
    val publisher get()=if(id.matches(aco)) "المجموعات العربية" else if(id.matches(hindawi)) "هنداوي" else ""
    val remote get()=when {
        id.matches(hindawi)->"https://downloads.hindawi.org/books/"+id.drop(1)+".pdf"
        id.matches(aco)->"https://mc.dlib.nyu.edu/files/books/$id/${id}_lo.pdf"
        else->""
    }
    val local get()=id.startsWith("pdf-")||id.startsWith("txt-")
    val readable get()=pages.isNotEmpty()||pdf||id.startsWith("txt-")
    fun json()=obj("id" to id,"title" to title,"author" to author,"url" to url,"topic" to topic)
    companion object {
        fun parse(j:JSONObject)=Book(j.getString("id"),j.getString("title"),j.optString("author"),
            j.optJSONArray("pages")?.let { a->List(a.length()){a.getString(it)} }.orEmpty(),j.optString("url"),j.optString("topic"))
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
    "source"->"المصدر لم يرسل نسخة PDF صالحة. جرّب لاحقًا أو اختر إصدارًا آخر."
    "space"->"لا توجد مساحة كافية لحفظ هذا الملف"
    "size"->"تجاوزت السعة المسموحة"
    "file"->"لم أتمكن من فتح الملف. اختر PDF غير محمي أو نص UTF-8"
    else->"تعذّر الاتصال. تحقّق من الإنترنت وحاول مجددًا"
}

private fun connection(address:String)=(URL(address).openConnection() as HttpURLConnection).apply {
    connectTimeout=12000
    readTimeout=25000
    setRequestProperty("User-Agent","WaqtiThameen/0.1 (+https://github.com/Aboodsh852)")
}
suspend fun request(path:String, body:JSONObject?=null, token:String="")=withContext(Dispatchers.IO) {
    val c=connection(if(path.startsWith("https://")) path else API+path)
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
suspend fun searchBooks(q:String, google:Boolean, page:Int):List<Book> {
    val term=Uri.encode(q.trim())
    if(google) {
        val data=request("https://www.googleapis.com/books/v1/volumes?q=$term&maxResults=15&startIndex=${page*15}")
        return arr(data.optJSONArray("items")).map { j->
            val v=j.getJSONObject("volumeInfo")
            Book("gb-"+j.getString("id"),v.optString("title").take(150),v.optJSONArray("authors")?.optString(0)?:"Google Books",
                url="https://books.google.com/books?id="+Uri.encode(j.getString("id")))
        }
    }
    val data=request("https://openlibrary.org/search.json?q=$term&fields=key,title,author_name&limit=15&page=${page+1}")
    return arr(data.optJSONArray("docs")).map { j->
        Book("ol-"+j.getString("key").substringAfterLast('/'),j.optString("title").take(150),
            j.optJSONArray("author_name")?.optString(0)?:"Open Library",url="https://openlibrary.org"+j.getString("key"))
    }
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
        if(account==null){prefs.edit().clear().apply();return}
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

class Library(val app:Application):AndroidViewModel(app) {
    val books=arr(JSONArray(app.assets.open("books.json").bufferedReader().use{it.readText()})).map(Book::parse)
    private val vault=Vault(app)
    private var account by mutableStateOf(vault.load())
    val token get()=account?.getString("token").orEmpty()
    val name get()=account?.getString("name")?:"قارئ"
    val owner get()=account?.getString("id")?:"guest"
    val logged get()=account!=null
    private val prefs get()=app.getSharedPreferences("shelf-$owner",0)
    private fun cached()=JSONObject(prefs.getString("data","{}")!!)
    var data by mutableStateOf(cached())
        private set
    private var version=prefs.getInt("version",0)
    private var changed=prefs.getBoolean("dirty",false)
    private val lock=Mutex()
    private var task:Job?=null
    var status by mutableStateOf("")
    var busy by mutableStateOf(false)
    var notice by mutableStateOf("")
    var conflict by mutableStateOf(false)
    var selection by mutableStateOf(books[6])
    var stock by mutableStateOf<List<String>>(emptyList())
    var currentPlan by mutableStateOf(JSONObject())
    var admin by mutableStateOf(false)
    val nextPlan get()=currentPlan.optJSONObject("next")
    var period by mutableStateOf("2026-11")
    var parts by mutableIntStateOf(7)
    var day by mutableStateOf(LocalDate.now())
    init {
        viewModelScope.launch {
            stock=withContext(Dispatchers.IO) {
                app.assets.open("catalog.tsv").bufferedReader().use { it.readLines() }
            }
        }
        refresh()
    }
    suspend fun club(){
        val j=request("selection")
        if(j.optString("id").startsWith("club-")){
            currentPlan=j;selection=Book.parse(j)
            parts=j.optInt("parts",7).coerceIn(1,60)
            period=j.optString("period")
        }
    }
    private var lastRefresh=0L
    fun refresh(){
        day=LocalDate.now()
        if(logged)schedule()
        if(System.currentTimeMillis()-lastRefresh>60000) {
            lastRefresh=System.currentTimeMillis()
            viewModelScope.launch {
                runCatching{club()}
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
    fun int(key:String,default:Int=0)=data.optInt(key,default)
    fun str(key:String)=data.optString(key)
    fun markers(b:Book):List<Int>{
        val old=int("mark-"+b.id,-1)
        return (str("marks-"+b.id).split(",").mapNotNull{it.toIntOrNull()}+old).filter{it>=0}.distinct().sorted()
    }
    fun toggleMark(b:Book,page:Int)=edit{
        val marks=markers(b)
        val result=if(page in marks)marks-page else (marks+page).takeLast(100)
        put("marks-"+b.id,result.joinToString(","))
        put("mark-"+b.id,result.lastOrNull()?:-1)
    }
    val goal get()=int("goal",20).coerceIn(5,120)
    val minutes get()=int("min-$day")
    val streak get():Int {
        var d=if(minutes>0)day else day.minusDays(1)
        var count=0
        while(int("min-$d")>0 && count<3650){count++;d=d.minusDays(1)}
        return count
    }
    val week get()=(0L..6L).sumOf{int("min-${day.minusDays(it)}")}
    val all get()=(listOf(selection)+books+arr(data.optJSONArray("custom")).map(Book::parse)).distinctBy{it.id}
    fun find(id:String)=all.find{it.id==id}
    fun saved(b:Book)=data.optBoolean("saved-"+b.id)
    val finished get()=all.count { data.optBoolean("done-"+it.id) }
    private fun persist() {
        prefs.edit().putString("data",data.toString()).putInt("version",version).putBoolean("dirty",changed).apply()
    }
    private fun edit(action:JSONObject.()->Unit) {
        data=JSONObject(data.toString()).apply(action)
        changed=true
        persist()
        if(logged) schedule()
    }
    fun set(key:String,value:Any)=edit { put(key,value) }
    private fun JSONObject.add(b:Book) {
        if(find(b.id)==null)put("custom",(optJSONArray("custom")?:JSONArray()).put(b.json()))
    }
    fun recent():List<Book>{
        val ids=(listOf(str("last"))+str("recent").split(",")).distinct().filter{it.isNotEmpty()}
        val map=all.associateBy{it.id}
        return ids.mapNotNull{map[it]}
    }
    fun save(b:Book)=edit { add(b);put("saved-"+b.id,!saved(b)) }
    fun position(b:Book,p:Int,n:Int)=edit{
        add(b);put("last",b.id);put("pos-"+b.id,p);put("total-"+b.id,n)
        put("recent",(listOf(b.id)+str("recent").split(",")).distinct().take(10).joinToString(","))
    }
    fun note(b:Book,n:String)=edit{ add(b); put("note-"+b.id,n) }
    fun log(minutes:Int,book:Book?=null) {
        day=LocalDate.now()
        edit {
            put("min-$day",this@Library.minutes+minutes.coerceIn(1,180))
            if(book!=null){add(book);put("last",book.id)}
        }
        notice="أُضيفت ${ar(minutes)} د إلى وردك"
    }
    private fun schedule(){
        task?.cancel()
        task=viewModelScope.launch { delay(750);sync() }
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
            conflict=false; persist()
            status=if(changed)"بانتظار المزامنة" else "مكتبتك متزامنة"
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
    private fun switch(to:JSONObject?) {
        task?.cancel()
        vault.save(to);account=to;admin=false
        data=cached();version=prefs.getInt("version",0);changed=prefs.getBoolean("dirty",false)
        status="";conflict=false
    }
    suspend fun auth(path:String,input:JSONObject) {
        val session=request(path,input)
        switch(session)
        role()
        sync()
    }
    suspend fun leave(password:String?=null) {
        if(password!=null) {
            request("delete",obj("password" to password),token)
            prefs.edit().clear().apply()
            libraryDir.deleteRecursively()
        } else {
            sync()
            runCatching{request("logout",JSONObject(),token)}
        }
        switch(null)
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
    suspend fun content(b:Book, progress:(Int)->Unit={}):File=withContext(Dispatchers.IO) {
        val f=file(b)
        if(!f.exists()&&!b.local&&b.remote.isNotEmpty()) {
            val c=connection(b.remote)
            val tmp=File.createTempFile("download",".part",f.parentFile)
            try {
                if(c.responseCode!=200) throw ServiceError("source")
                val bytes=c.contentLengthLong
                val limit=300_000_000L
                if(bytes>limit)throw ServiceError("size")
                if(f.parentFile!!.usableSpace<bytes.coerceAtLeast(1L)+32_000_000)throw ServiceError("space")
                c.inputStream.buffered().use{src->
                    tmp.outputStream().buffered().use{dest->
                        val chunk=ByteArray(65536)
                        var count=0L
                        var shown=-1
                        while(true){
                            ensureActive()
                            val n=src.read(chunk)
                            if(n<0)break
                            count+=n
                            if(count>limit)throw ServiceError("size")
                            dest.write(chunk,0,n)
                            val percent=if(bytes>0)((count*100)/bytes).toInt().coerceAtMost(99) else -1
                            if(percent!=shown){shown=percent;withContext(Dispatchers.Main){progress(percent)}}
                        }
                        if(bytes>0&&count!=bytes)throw ServiceError("source")
                    }
                }
                val header=tmp.inputStream().use { it.readBytesPrefix() }
                if(!header.contains("%PDF-"))throw ServiceError("source")
                android.graphics.pdf.PdfRenderer(android.os.ParcelFileDescriptor.open(tmp,android.os.ParcelFileDescriptor.MODE_READ_ONLY)).use{
                    if(it.pageCount==0)throw ServiceError("source")
                }
                if(!tmp.renameTo(f))throw ServiceError("space")
            }finally{tmp.delete();c.disconnect()}
        }
        if(!f.exists())throw ServiceError("file")
        f
    }
    private fun InputStream.readBytesPrefix():String{
        val buf=ByteArray(1024)
        return String(buf,0,read(buf).coerceAtLeast(0),Charsets.US_ASCII)
    }
}
