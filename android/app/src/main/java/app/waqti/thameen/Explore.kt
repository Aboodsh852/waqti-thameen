package app.waqti.thameen

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.text.input.*
import androidx.compose.foundation.text.KeyboardOptions
import kotlinx.coroutines.*
import org.json.JSONObject

import androidx.compose.runtime.saveable.rememberSaveable
import android.net.Uri

@Composable fun BookRow(b:Book,resume:Boolean=false) {
    val n=nav;val s=lib
    val total=s.int("total-"+b.id)
    val pos=s.int("pos-"+b.id)+1
    Row(fill.clip(round).background(if(resume)Mist else Paper).border(1.dp,Line,round)
        .clickable{if(resume&&b.readable)n.read(b) else n.detail(b)}.padding(12.dp),
        horizontalArrangement=gap,verticalAlignment=Alignment.CenterVertically) {
        Cover(b,Modifier.width(55.dp))
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(4.dp)){
            Label(b.title,16,Ink,true,lines=2)
            Label(b.author,13,Muted,lines=1)
            if(total>0){
                Meter(pos.toFloat()/total,track=Color(0xffD9E9E9))
                Label("صفحة ${ar(pos)} من ${ar(total)}",12,Teal)
            } else Label(when{
                b.local->"ملف شخصي"
                b.pdf->if(s.file(b).exists())"جاهز بلا اتصال" else "PDF  ·  "+b.publisher
                b.readable->"متاح بلا إنترنت"
                b.url.isNotEmpty()->"بيانات الكتاب"
                else->"أرشيف المبادرة"
            },12,Teal)
        }
        if(resume) Icon(O.ChevronLeft,null,tint=Teal)
        else if(b.pdf)Glyph(O.AutoStories,"اقرأ مباشرة"){n.origin=n.overlay;n.read(b)}
        else Glyph(if(s.saved(b))F.Bookmark else O.BookmarkBorder,"حفظ الكتاب"){s.save(b)}
    }
}
@Composable fun Shelf(import:()->Unit) {
    val s=lib;val n=nav
    var query by rememberSaveable{mutableStateOf("")}
    var google by rememberSaveable{mutableStateOf(false)}
    var page by rememberSaveable{mutableIntStateOf(0)}
    var term by rememberSaveable{mutableStateOf("")}
    var results by remember{mutableStateOf<List<Book>?>(null)}
    var error by remember{mutableStateOf("")}
    var attempt by remember{mutableIntStateOf(0)}
    LaunchedEffect(term,page,google,attempt){
        if(term.isEmpty())return@LaunchedEffect
        error="";results=null
        try { results=searchBooks(term,google,page) }
        catch(e:Exception){if(e !is CancellationException)error="تعذّر البحث. جرّب الفهرس الآخر أو أعد المحاولة."}
    }
    Page("مكتبتي",extra={Glyph(O.FileUpload,"استيراد ملف",import)}){
        Portal()
        Field(query,"ابحث بالعنوان أو المؤلف"){query=it}
        Choices(listOf("الكل","المحفوظة","بحث عالمي","فوائدي","المنزّلة","السجل"),n.filter){n.filter=it}
        if(n.filter==2) {
            Choices(listOf("Open Library","Google Books"),if(google)1 else 0){google=it==1;page=0}
            Action("ابحث في الفهرس",O.Search,enabled=query.isNotBlank()){page=0;term=query.trim();attempt++}
            Label("يعرض الفهرس بيانات الكتب. افتح المصدر لمعرفة خيارات القراءة أو الاستعارة المتاحة لكل عنوان.",14,Muted)
            if(error.isNotBlank())Label(error)
            else if(term.isNotEmpty()){
                if(results==null)LinearProgressIndicator(fill)
                results?.let { books->
                    if(books.isEmpty())Label("لا توجد نتائج أخرى لهذا البحث")
                    books.forEach { BookRow(it) }
                    Row(fill,horizontalArrangement=gap) {
                        if(page>0)Action("السابق",mod=Modifier.weight(1f),light=true){page--}
                        if(books.size==15)Action("المزيد",mod=Modifier.weight(1f)){page++}
                    }
                }
            }
        }else{
            if(n.filter==0) {
                Action("أضف كتابًا من جهازك  ·  PDF أو TXT",O.Add,light=true,doIt=import)
                Label("يبقى الملف على الجهاز. تُزامَن بيانات الكتاب وفوائدك مع حسابك.",12,Muted)
            }
            val list=(if(n.filter==5)s.recent() else (s.books+s.all).distinctBy{it.id}).filter {
                (it.title+" "+it.author).contains(query.trim(),true)&&when(n.filter){
                    1->s.saved(it)
                    3->s.str("note-"+it.id).isNotBlank()
                    4->(it.pdf||it.local)&&s.file(it).isFile
                    else->true
                }
            }
            if(list.isEmpty())Label(when(n.filter){1->"اضغط إشارة الحفظ بجوار أي كتاب لتجده هنا.";3->"دوّن أول فائدة من صفحة كتابك.";else->"لم تجد كتابك؟ جرّب البحث العالمي."},15,Muted)
            list.forEach { b->
                BookRow(b)
                if(n.filter==3)Label(s.str("note-"+b.id),15,Muted)
            }
        }
    }
}
@Composable fun Detail(b:Book) {
    val n=nav;val s=lib;val browser=LocalUriHandler.current
    val key="done-"+b.id
    val done=s.data.optBoolean(key)
    Page("عن الكتاب",true,{Glyph(if(s.saved(b))F.Bookmark else O.BookmarkBorder,"حفظ"){s.save(b)}}){
        Column(fill.background(Mist,round).padding(17.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            Cover(b,Modifier.width(112.dp))
            Spacer(Modifier.height(12.dp))
            Label(b.title,21,Ink,true,center=true)
            Label(b.author,14,Muted)
        }
        if(b.readable) {
            Action(if(s.int("total-"+b.id)>0)"تابع القراءة" else "افتح الكتاب",O.AutoStories){n.read(b)}
            if(b.pdf&&!b.local){
                var offline by remember(b){mutableStateOf(s.file(b).isFile)}
                Label("${b.publisher}  ·  ${b.subject}  •  "+if(offline)"متاح الآن بلا اتصال" else "تنزيل مرة واحدة عند الفتح",13,Muted)
                if(offline)TextButton({
                    if(s.file(b).delete()){offline=false;s.notice="أُزيل التنزيل واحتُفظ بموضعك"}
                }){Label("إزالة التنزيل من هذا الجهاز",13,Teal)}
                if(s.admin)Action("إنشاء خطة لهذا الكتاب",O.Event,light=true){
                    n.planBook=b;n.overlay="admin";n.book=null;n.origin=""
                }
            }
        } else if(b.id.startsWith("club-")){
            if(b==s.selection)PlanReader(b)
            Action("الانتقال إلى قناة المبادرة",O.OpenInNew,light=true){browser.openUri(CHANNEL)}
        } else if(b.url.startsWith("https://openlibrary.org/")||b.url.startsWith("https://books.google.com/")){
            Action("افتح بيانات الكتاب في المصدر",O.OpenInNew){browser.openUri(b.url)}
        }
        Row(fill,horizontalArrangement=Arrangement.spacedBy(10.dp)){
            Action("جلسة قراءة",O.Timer,Modifier.weight(1f),true){n.dialog="timer"}
            Action("دوّن فائدة",O.Edit,Modifier.weight(1f),true){n.dialog="note"}
        }
        if(s.str("note-"+b.id).isNotBlank())Panel { Label("فوائدي الخاصة",15,Teal,true);Label(s.str("note-"+b.id)) }
        Row(fill.clickable{s.set(key,!done)},verticalAlignment=Alignment.CenterVertically){
            Checkbox(done,{s.set(key,it)});Label("أتممت هذا الكتاب")
        }
        if(!b.local) {
            Head("تجارب القرّاء")
            Feed(b)
        }
    }
}
@Composable fun About(){
    val browser=LocalUriHandler.current
    Page("عن المبادرة",true){
        Box(fill,contentAlignment=Alignment.Center){Brand(155)}
        Label("نقرأ معًا، ونرتقي مع كل صفحة",21,Teal,true,fill,center=true)
        Label("انطلقت «وقتي ثمين» في ٢٠٢٠ مع ركوة ومحبرة، برعاية جمعية الارتقاء الخيرية في إربد. يلتقي القرّاء حول كتاب، يقسّمونه إلى أوراد، ويتبادلون ما استوقفهم حتى موعد الختم.")
        Monthly()
        Panel {
            Label("من ذاكرة المبادرة",18,Ink,true)
            Label("٢٠٢٠   •   قراءة الداء والدواء زمن الحجر")
            Label("٢٠٢٥   •   لقاء قارئ ركوة الثاني")
            Label("مايو ٢٠٢٦   •   رواء مكة، الكتاب ٤٩")
            Label("سبتمبر ٢٠٢٦   •   وصول السلسلة إلى الكتاب ٥١")
            Label("نوفمبر ٢٠٢٦   •   سبعة أوراد من نقطة تفتيش")
        }
        Label("نسخة تجريبية مستقلة. متابعة الورد هنا لا تسجّلك تلقائيًا في سحوبات الجمعية.",14,Muted)
        Action("قناة وقتي ثمين",O.OpenInNew){browser.openUri(CHANNEL)}
        Action("أرشيف جمعية الارتقاء",O.History,light=true){browser.openUri("https://alerteqaa.org/archive/p-waqti-thameen")}
    }
}

@Composable fun Connect(){
    val n=nav
    Panel(color=Mist){
        Label("انضم إلى القرّاء",17,Ink,true)
        Label("سجّل الدخول لمشاركة تجربتك والاطّلاع على آراء القرّاء والمشاركة في المسابقة.",14,Muted)
        Action("دخول أو تسجيل",O.Person){n.go(4)}
    }
}
@Composable fun Community(){
    val n=nav;val s=lib
    Page("مجلس القرّاء",extra={Glyph(O.Info,"عن المبادرة"){n.overlay="about"}}){
        Monthly()
        Upcoming()
        Panel(color=Mist) {
            Label("سؤال المجلس",14,Teal,true)
            Label("أيّ فكرة غيّرت نظرتك إلى الوقت هذا الأسبوع؟",18,Ink,true)
            Action("شارك فائدة من كتاب الشهر",O.Forum){n.detail(s.selection)}
        }
        Head("أحدث التجارب")
        Feed(null)
    }
}
@Composable fun Feed(book:Book?){
    val s=lib
    if(!s.logged){Connect();return}
    var posts by remember{mutableStateOf<List<JSONObject>?>(null)}
    var error by remember{mutableStateOf("")}
    var update by remember{mutableIntStateOf(0)}
    var body by remember{mutableStateOf("")}
    var stars by remember{mutableIntStateOf(0)}
    var confirm by remember{mutableStateOf<JSONObject?>(null)}
    LaunchedEffect(update,s.owner){
        error=""
        try { posts=arr(request("posts"+(if(book!=null)"?book="+Uri.encode(book.id) else ""),token=s.token).getJSONArray("items")) }
        catch(e:Exception){error=message(e)}
    }
    if(book!=null)Panel{
        Label("ما الذي بقي معك بعد القراءة؟",16,Ink,true)
        Row {
            (1..5).forEach { i->IconButton({stars=if(stars==i)0 else i}){
                Icon(if(i<=stars)F.Star else O.StarBorder,ar(i),tint=if(i<=stars)Gold else Muted)
            }}
        }
        Field(body,"رأيك أو فائدة من الكتاب",600,multi=true){body=it}
        Label("سيظهر اسمك وما تكتبه لأعضاء المجتمع.",13,Muted)
        Action("نشر للمجتمع",O.Send,enabled=!s.busy&&body.trim().length>=3){
            s.runTask {
                request("posts",obj("book" to book.id,"title" to book.title,"stars" to stars,"body" to body),s.token)
                body="";stars=0;update++;s.notice="نُشرت مشاركتك"
            }
        }
    }
    if(error!=""){Label(error);Action("حاول مجددًا"){update++}}
    else if(posts==null)LinearProgressIndicator(fill)
    else if(posts!!.isEmpty())Label("لا توجد مشاركات بعد. اكتب أول تجربة من صفحة الكتاب.",14,Muted)
    posts?.forEach { p->
        Panel {
            Label(p.getString("name")+"  ·  "+p.getString("title"),15,Teal,true)
            if(p.getInt("stars")>0)Label("★".repeat(p.getInt("stars")),17,Gold)
            Label(p.getString("body"))
            TextButton({confirm=p}) { Label(if(p.getInt("mine")==1)"حذف مشاركتي" else "إخفاء وإبلاغ",12,Muted) }
        }
    }
    confirm?.let{ p->
        val mine=p.getInt("mine")==1
        Popup(if(mine)"حذف المشاركة؟" else "إخفاء وإبلاغ المشرف؟",{confirm=null}){
            Action("تأكيد"){s.runTask{
                request(if(mine)"remove" else "report",obj("id" to p.getString("id")),s.token)
                confirm=null;update++
            }}
        }
    }
}
