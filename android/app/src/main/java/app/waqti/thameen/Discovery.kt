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
import androidx.compose.runtime.saveable.rememberSaveable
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
import androidx.compose.animation.*
import androidx.compose.animation.core.*

import java.text.Normalizer
import java.time.LocalDate
import android.graphics.BitmapFactory
import android.graphics.Bitmap
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.absoluteValue

val hindawi=Regex("h[0-9]{8}")
val aco=Regex("(nyu|aub|auc|princeton|cornell|uaena|columbia)_aco[0-9]{6}")
private val eraseMarks=Regex("[\\p{M}ـ\\u200e\\u200f]")
private fun normalize(value:String)=Normalizer.normalize(value.lowercase(),Normalizer.Form.NFKD)
    .replace(eraseMarks,"").replace('ى','ي').replace('ة','ه').trim()
private fun entry(row:String):Book {
    val f=row.split('\t',limit=5)
    return Book(f[0],f[1],f[2].ifBlank{f[3]},topic=f[3])
}
fun Library.byCode(id:String):Book? {
    if(id.isBlank())return null
    return find(id)?:stock.firstOrNull{it.startsWith(id+"\t")}?.let(::entry)
}
val Book.subject get()=topic.ifBlank{when(id){
    "olive","train","club-nuqta"->"روايات"
    "letters","h25703937","h61851406"->"أدب"
    "h90463596"->"فلسفة"
    else->""
}}
private val topics=listOf("جميع المجالات","روايات","أدب","تاريخ","شعر","فلسفة","أديان","علوم","تراث","سير الأعلام","علوم اللغة","سياسة","تكنولوجيا","علم نفس","جغرافيا","فنون","أدب رحلات","قصص الأطفال","اقتصاد","قصص بوليسية","مسرحيات","علوم اجتماعية","نقد أدبي","إدارة أعمال","صحة","علوم البيئة","خيال علمي")
private data class Pick(val book:Book,val reason:String,val score:Int)

private suspend fun picks(rows:List<String>,recent:List<Book>,exclude:Set<String>,salt:Int):List<Pick> = withContext(Dispatchers.Default) {
    if(rows.isEmpty())return@withContext emptyList()
    val authors=recent.map { it.author }.filter { it !in topics && it.length>5 }
    val subjects=recent.map { it.subject }.filter{it!=""}.distinct()
    val tokens=recent.firstOrNull()?.title?.let{normalize(it).split(" ").filter{v->v.length>=4&&v !in listOf("كتاب","مقدمه","الجزء")}}.orEmpty()
    val best=mutableListOf<Pick>()
    for(i in rows.indices){
        if(i%250==0)ensureActive()
        val row=rows[(i+(salt%rows.size).absoluteValue)%rows.size]
        val b=entry(row)
        if(b.id in exclude || b.title.none{it in 'ء'..'ي'}||b.title.length>68)continue
        val topicIndex=subjects.indexOf(b.topic)
        val author=authors.contains(b.author)
        val similar=tokens.any{row.substringAfterLast('\t').contains(it)}
        val score=when{
            author->110
            similar&&topicIndex>=0->98
            topicIndex>=0->85-10*topicIndex
            similar->67
            b.topic in listOf("أدب","روايات","تاريخ","علوم","أدب رحلات")->28
            else->15
        }
        if(best.size>=8&&best.last().score>=score)continue
        if(best.any{it.book.title.substringBefore(" · ")==b.title.substringBefore(" · ")})continue
        val why=when{
            author->"للمؤلف نفسه"
            topicIndex>=0->"من ${b.topic}"
            similar->"موضوع قريب"
            else->b.topic
        }
        best.add(Pick(b,why,score));best.sortByDescending{it.score}
        if(best.size>8)best.removeAt(8)
        if(i>600&&recent.isEmpty()&&best.size==8)break
    }
    best
}

@Composable fun ForYou() {
    val s=lib;val n=nav
    var salt by rememberSaveable{mutableIntStateOf(s.day.dayOfYear*53)}
    val recent=s.recent().take(4)
    val stock=s.stock
    val ids=recent.map{it.id}
    var results by remember{mutableStateOf<List<Pick>>(emptyList())}
    LaunchedEffect(stock.size,ids,salt,s.finished){
        results=picks(stock,recent,(s.all.filter{s.data.optBoolean("done-"+it.id)}.map{it.id}+ids).toSet(),salt)
    }
    Column(fill,Arrangement.spacedBy(8.dp)){
        Head(if(recent.isEmpty())"مختارات اليوم" else "اخترنا لك","بدّل الترشيحات"){salt+=367}
        if(recent.isNotEmpty())Label("بعد قراءتك «${recent.first().title}»",13,Muted,lines=1)
        if(results.isEmpty())LoadingRow("نرتّب رفّك")
        else LazyRow(horizontalArrangement=Arrangement.spacedBy(14.dp),contentPadding=PaddingValues(vertical=5.dp)){
            items(results,key={it.book.id}){p->
                Column(Modifier.width(112.dp).clickable{n.detail(p.book)},Arrangement.spacedBy(5.dp)){
                    Cover(p.book,fill)
                    Label(p.book.title,14,Ink,true,lines=2)
                    Label(p.reason,12,Teal,lines=1)
                }
            }
        }
    }
}

@Composable fun Catalog(){
    val s=lib;val n=nav
    val rows=s.stock
    var source by rememberSaveable{mutableIntStateOf(0)}
    var topic by rememberSaveable{mutableIntStateOf(0)}
    var q by rememberSaveable{mutableStateOf("")}
    var page by rememberSaveable{mutableIntStateOf(0)}
    var busy by remember{mutableStateOf(true)}
    var matches by remember{mutableStateOf<List<String>>(emptyList())}
    var previous by rememberSaveable{mutableStateOf("")}
    val scroll=rememberLazyListState()
    val scope=rememberCoroutineScope()
    LaunchedEffect(rows.size,source,topic,q) {
        busy=true
        if(q!="")delay(245)
        val words=normalize(q).split(" ").filter{it.isNotBlank()}
        val key="$source/$topic/$q"
        val reset=key!=previous
        if(reset){page=0;previous=key}
        matches=withContext(Dispatchers.Default) {
            rows.filter { line ->
                (source==0||(source==1)==line.startsWith("h")) &&
                (topic==0||line.contains("\t"+topics[topic]+"\t")) &&
                (words.isEmpty()||words.all{line.substringAfterLast('\t').contains(it)})
            }
        }
        busy=rows.isEmpty()
        if(reset&&scroll.firstVisibleItemIndex>0)scroll.scrollToItem(0)
    }
    val shown=remember(matches,page){matches.drop(page*12).take(12).map(::entry)}
    Column(fill.padding(horizontal=18.dp).padding(top=12.dp),Arrangement.spacedBy(10.dp)){
        Row(fill,verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)){
            Glyph(O.ArrowForward,"رجوع"){n.back()}
            Label("مكتبة الـ PDF",22,Ink,true,Modifier.weight(1f))
            Glyph(O.Shuffle,"فاجئني بكتاب"){matches.randomOrNull()?.let{n.detail(entry(it))}}
        }
        Field(q,"ابحث في الكتب المتاحة للقراءة"){q=it}
        Choices(listOf("المصدران","هنداوي","المجموعات العربية"),source){source=it}
        Choices(topics,topic){topic=it}
        if(busy)LoadingRow("نبحث بين الرفوف")
        else {
            Row(fill,verticalAlignment=Alignment.CenterVertically) {
                Label("${ar(matches.size)} نتيجة",14,Teal,true,Modifier.weight(1f))
                Label("صفحة ${ar(page+1)} من ${ar(((matches.size+11)/12).coerceAtLeast(1))}",12,Muted)
            }
            LazyColumn(Modifier.weight(1f),scroll,verticalArrangement=Arrangement.spacedBy(11.dp),contentPadding=PaddingValues(bottom=30.dp)){
                if(matches.isEmpty())item {
                    Panel(color=Mist){Label("لا توجد نتائج بهذه الفلاتر.");Action("إظهار كل الكتب"){topic=0;q="";source=0}}
                }
                items(shown,key={it.id}){b->BookRow(b)}
                item{
                    Row(fill,horizontalArrangement=gap){
                        if(page>0)Action("السابق",mod=Modifier.weight(1f),light=true){page--;scope.launch{scroll.scrollToItem(0)}}
                        if((page+1)*12<matches.size)Action("المزيد",mod=Modifier.weight(1f)){page++;scope.launch{scroll.scrollToItem(0)}}
                    }
                    Spacer(Modifier.height(8.dp))
                    Label("هذه أغطية فنية للفهرس. تُفتح نسخة الناشر أو المسح الأصلي عند التنزيل، وقد تختلف الإتاحة حسب المصدر.",12,Muted)
                }
            }
        }
    }
}

@Composable fun Portal(){
    val n=nav;val s=lib
    Row(fill.clip(round).background(Brush.linearGradient(listOf(Ink,Teal))).clickable{n.overlay="catalog"}.padding(17.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)){
        Box(Modifier.size(46.dp).background(Honey,CircleShape),contentAlignment=Alignment.Center){Icon(O.LocalLibrary,null,tint=Ink)}
        Column(Modifier.weight(1f)){
            Label("استكشف مكتبة PDF",17,Paper,true)
            Label(if(s.stock.isEmpty())"جارٍ تجهيز الفهرس…" else "${ar(s.stock.size)} عنوانًا ومجلدًا  ·  بحث دون اتصال",12,Paper)
        }
        Icon(O.ChevronLeft,null,tint=Paper)
    }
}

private val photos=ConcurrentHashMap<Int,ImageBitmap>()
@Composable fun Painting(b:Book) {
    val ctx=LocalContext.current
    val cover=listOf("train","letters","olive").indexOf(b.id)
    val tile=when(b.subject){
        "تاريخ","سير الأعلام"->1
        "فلسفة","تكنولوجيا","علوم"->2
        "علوم البيئة","صحة","قصص الأطفال"->3
        "أدب رحلات","جغرافيا"->4
        "شعر","علوم اللغة"->5
        else->(b.id.hashCode()%6).absoluteValue
    }
    val key=if(cover>=0)cover else tile+3
    var bitmap by remember(key){mutableStateOf(photos[key])}
    LaunchedEffect(key){
        if(bitmap==null)bitmap=withContext(Dispatchers.IO) {
            synchronized(photos){
                if(photos[key]==null) {
                    val src=BitmapFactory.decodeResource(ctx.resources,if(cover>=0)R.drawable.jackets else R.drawable.atlas,BitmapFactory.Options().apply{ inSampleSize=2 })
                    val w=src.width/3;val h=src.height/(if(cover>=0)1 else 2)
                    for(j in 0 until (if(cover>=0)3 else 6)){
                        photos[j+(if(cover<0)3 else 0)]=Bitmap.createBitmap(src,(j%3)*w+2,(j/3)*h+2,w-4,h-4).asImageBitmap()
                    }
                    src.recycle()
                }
                photos[key]
            }
        }
    }
    if(bitmap!=null)Image(bitmap!!,b.title,Modifier.fillMaxSize(),contentScale=ContentScale.FillBounds)
    if(cover<0)BoxWithConstraints(Modifier.fillMaxSize()){
        val large=maxWidth>=90.dp
        Column(Modifier.fillMaxWidth().padding(horizontal=if(large)8.dp else 4.dp,vertical=if(large)12.dp else 5.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            Text(b.title,fontFamily=Plex,fontWeight=FontWeight.Bold,fontSize=if(large)14.sp else 9.sp,lineHeight=if(large)20.sp else 12.sp,color=Paper,maxLines=if(large)3 else 2,overflow=TextOverflow.Ellipsis,textAlign=TextAlign.Center)
            if(large&&b.title.length<25)Label("◆",10,Honey)
        }
    }
}
@Composable fun LoadingRow(title:String,percent:Int=-1) {
    val pulse=rememberInfiniteTransition(label="turn")
    val angle by pulse.animateFloat(0f,180f,infiniteRepeatable(tween(1400,easing=FastOutSlowInEasing)),label="sand")
    Row(fill.padding(vertical=13.dp),horizontalArrangement=Arrangement.spacedBy(11.dp),verticalAlignment=Alignment.CenterVertically){
        Icon(O.HourglassEmpty,null,Modifier.size(30.dp).graphicsLayer {rotationZ=angle},Teal)
        Column(Modifier.weight(1f),Arrangement.spacedBy(7.dp)){
            Label(if(percent<0)title else "$title  ·  ${ar(percent)}٪",15,Teal,true)
            if(percent>=0)Meter(percent/100f) else LinearProgressIndicator(fill,color=Gold,trackColor=Mist)
        }
    }
}
