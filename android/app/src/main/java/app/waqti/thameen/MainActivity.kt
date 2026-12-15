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

import android.os.Bundle
import androidx.activity.*
import androidx.activity.compose.*
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.runtime.saveable.rememberSaveable
import android.graphics.BitmapFactory
import android.graphics.Bitmap
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import java.time.format.DateTimeFormatter
import java.util.Locale

val Teal=Color(0xff207E86)
val Aqua=Color(0xff1390A2)
val Gold=Color(0xffDEB951)
val Honey=Color(0xffFCE097)
val Ink=Color(0xff123E43)
val Muted=Color(0xff587377)
val Mist=Color(0xffEFF8F8)
val Line=Color(0xffE3EEEE)
val Paper=Color.White
val Plex=FontFamily(Font(R.font.plex),Font(R.font.plexbold,FontWeight.Bold))
val Script=FontFamily(Font(R.font.amiri))
val round=RoundedCornerShape(20.dp)
val fill=Modifier.fillMaxWidth()
val gap=Arrangement.spacedBy(14.dp)
val O=Icons.Outlined
val F=Icons.Filled

class MainActivity:ComponentActivity(){
    private val store by viewModels<Library>()
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent{
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                MaterialTheme(colorScheme=lightColorScheme(primary=Teal,secondary=Aqua,onPrimary=Paper,
                    background=Paper,surface=Paper,onSurface=Ink,onBackground=Ink,primaryContainer=Mist,outline=Muted)) {
                    ProvideTextStyle(TextStyle(fontFamily=Plex,color=Ink,fontSize=15.sp)) { Waqti(store) }
                }
            }
        }
    }
    override fun onResume(){ super.onResume();store.refresh() }
}

@Stable class Route {
    var tab by mutableIntStateOf(0)
    var overlay by mutableStateOf("")
    var book by mutableStateOf<Book?>(null)
    var dialog by mutableStateOf("")
    var filter by mutableIntStateOf(0)
    var origin by mutableStateOf("")
    var planBook by mutableStateOf<Book?>(null)
    fun go(i:Int,f:Int=0){tab=i;filter=f;overlay="";dialog="";book=null;origin="";planBook=null}
    fun detail(b:Book){if(overlay!="detail")origin=overlay;book=b;overlay="detail"}
    fun read(b:Book){book=b;overlay="reader"}
    fun back(){when(overlay){
        "reader"->overlay="detail"
        "detail"->{overlay=origin;origin="";book=null}
        else->{overlay="";book=null;origin=""}
    }}
}
val LocalRoute=staticCompositionLocalOf<Route>{error("route")}
val LocalStore=staticCompositionLocalOf<Library>{error("store")}
val nav:Route @Composable get()=LocalRoute.current
val lib:Library @Composable get()=LocalStore.current

@Composable fun Label(text:String,size:Int=15,color:Color=Ink,bold:Boolean=false,mod:Modifier=Modifier,
                      lines:Int=Int.MAX_VALUE,center:Boolean=false) {
    Text(text,mod,color=color,fontSize=size.sp,lineHeight=(size*1.52f).sp,fontFamily=Plex,
        fontWeight=if(bold)FontWeight.Bold else FontWeight.Normal,maxLines=lines,
        overflow=TextOverflow.Ellipsis,textAlign=if(center)TextAlign.Center else TextAlign.Start)
}
@Composable fun Glyph(icon:ImageVector,title:String,action:()->Unit) {
    IconButton(action,Modifier.size(44.dp).background(Mist,CircleShape)){Icon(icon,title,tint=Teal,modifier=Modifier.size(23.dp))}
}
@Composable fun Action(title:String,icon:ImageVector?=null,mod:Modifier=fill,light:Boolean=false,enabled:Boolean=true,doIt:()->Unit){
    Button(doIt,mod.heightIn(min=49.dp),enabled=enabled,shape=RoundedCornerShape(15.dp),
        colors=ButtonDefaults.buttonColors(containerColor=if(light)Mist else Teal,contentColor=if(light)Teal else Paper),
        contentPadding=PaddingValues(horizontal=12.dp,vertical=9.dp)) {
        if(icon!=null){Icon(icon,null,Modifier.size(20.dp));Spacer(Modifier.width(7.dp))}
        Label(title,15,if(light)Teal else Paper,true,center=true)
    }
}
@Composable fun Panel(mod:Modifier=fill,color:Color=Paper,block:@Composable ColumnScope.()->Unit) {
    Column(mod.clip(round).background(color).border(1.dp,Line,round).padding(16.dp),Arrangement.spacedBy(10.dp),content=block)
}
@Composable fun Head(title:String,more:String="",action:()->Unit={}) {
    Row(fill,verticalAlignment=Alignment.CenterVertically) {
        Label(title,20,Ink,true,Modifier.weight(1f))
        if(more.isNotBlank()) Row(Modifier.clip(round).clickable(onClick=action).padding(vertical=7.dp),verticalAlignment=Alignment.CenterVertically) {
            Label(more,13,Teal,true);Icon(O.ChevronLeft,null,tint=Teal,modifier=Modifier.size(17.dp))
        }
    }
}
@Composable fun Page(title:String,back:Boolean=false,extra:(@Composable ()->Unit)?=null,block:@Composable ColumnScope.()->Unit) {
    val n=nav
    Column(fill.verticalScroll(rememberScrollState()).padding(horizontal=20.dp,vertical=14.dp),gap) {
        Row(fill,verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)){
            if(back)Glyph(O.ArrowForward,"رجوع"){n.back()}
            Label(title,24,Ink,true,Modifier.weight(1f));extra?.invoke()
        }
        block()
        Spacer(Modifier.height(15.dp))
    }
}
@Composable fun Field(value:String,hint:String,limit:Int=150,secret:Boolean=false,multi:Boolean=false,
                      keyboard:KeyboardType=KeyboardType.Text,change:(String)->Unit) {
    OutlinedTextField(value,{change(it.take(limit))},fill,shape=RoundedCornerShape(15.dp),singleLine=!multi,minLines=if(multi)3 else 1,
        textStyle=TextStyle(fontFamily=Plex,fontSize=16.sp,color=Ink,textDirection=if(keyboard==KeyboardType.Text)TextDirection.Content else TextDirection.Ltr),
        label={Label(hint,13,Muted)},visualTransformation=if(secret)PasswordVisualTransformation() else VisualTransformation.None,
        keyboardOptions=KeyboardOptions(keyboardType=if(secret)KeyboardType.Password else keyboard))
}
@Composable fun Choices(labels:List<String>,current:Int,select:(Int)->Unit) {
    Row(fill.horizontalScroll(rememberScrollState()),Arrangement.spacedBy(7.dp)) {
        labels.forEachIndexed { i,title->
            val on=i==current
            Box(Modifier.clip(CircleShape).background(if(on)Teal else Mist).clickable{select(i)}.padding(horizontal=15.dp,vertical=10.dp)){
                Label(title,14,if(on)Paper else Teal,true)
            }
        }
    }
}
@Composable fun Meter(fraction:Float,color:Color=Teal,track:Color=Line) {
    Box(fill.height(6.dp).clip(CircleShape).background(track)){
        Box(Modifier.fillMaxHeight().fillMaxWidth(fraction.coerceIn(0f,1f)).background(color,CircleShape))
    }
}
@Composable fun Brand(size:Int){
    Image(painterResource(R.drawable.brand),"شعار مبادرة وقتي ثمين",Modifier.size((size*.77).dp,size.dp),contentScale=ContentScale.Crop)
}
@Composable fun Cover(b:Book,mod:Modifier) {
    Box(mod.aspectRatio(.67f).shadow(5.dp,RoundedCornerShape(9.dp)).clip(RoundedCornerShape(9.dp))
        .background(Brush.linearGradient(listOf(if(b.id=="club-nuqta")Color(0xff125C63) else Teal,Ink))),
        contentAlignment=Alignment.Center) {
        Painting(b)
        Box(Modifier.fillMaxSize().background(Brush.horizontalGradient(0f to Color.Black.copy(.15f),.026f to Paper.copy(.17f),.055f to Color.Black.copy(.09f),.09f to Color.Transparent)))
    }
}
@Composable private fun Waqti(s:Library) {
    val n=remember{Route()}
    val holder=rememberSaveableStateHolder()
    val snack=remember{SnackbarHostState()}
    var opening by rememberSaveable{mutableStateOf(true)}
    LaunchedEffect(Unit){delay(650);opening=false}
    val importFile=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()){uri->
        if(uri!=null)s.runTask{n.read(s.import(uri))}
    }
    val tabs=listOf("الرئيسية" to O.Home,"المكتبة" to O.MenuBook,"المجتمع" to O.Groups,"التحديات" to O.EmojiEvents,"حسابي" to O.Person)
    LaunchedEffect(s.notice) {
        if(s.notice.isNotBlank()){snack.showSnackbar(s.notice);s.notice=""}
    }
    BackHandler(n.overlay!=""||n.tab!=0){if(n.overlay!="")n.back() else n.go(0)}
    CompositionLocalProvider(LocalStore provides s,LocalRoute provides n) {
        Scaffold(modifier=Modifier.imePadding(),snackbarHost={ SnackbarHost(snack) },bottomBar={
            if(n.overlay=="") Column(Modifier.navigationBarsPadding()) {
                HorizontalDivider(color=Line)
                Row(fill.padding(top=6.dp,bottom=5.dp),verticalAlignment=Alignment.CenterVertically) {
                    tabs.forEachIndexed { i,(title,icon)->
                        val active=n.tab==i
                        Column(Modifier.weight(1f).clip(round).clickable{n.go(i)}.padding(vertical=3.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                            Box(Modifier.size(51.dp,33.dp).background(if(active)Mist else Paper,CircleShape),contentAlignment=Alignment.Center) {
                                Icon(icon,null,Modifier.size(25.dp),if(active)Teal else Muted)
                            }
                            Label(title,12,if(active)Teal else Muted,active)
                        }
                    }
                }
            }
        }){ pads->
            Box(Modifier.fillMaxSize().padding(pads),contentAlignment=Alignment.TopCenter) {
                Box(Modifier.widthIn(max=720.dp).fillMaxSize()) {
                    val page=n.overlay.ifEmpty{"tab"+n.tab}
                    val enter=remember(page){Animatable(0f)}
                    LaunchedEffect(page){enter.animateTo(1f,tween(280,easing=FastOutSlowInEasing))}
                    Box(Modifier.fillMaxSize().graphicsLayer{
                        alpha=enter.value
                        translationY=(1f-enter.value)*32f
                    }){
                    holder.SaveableStateProvider(s.owner+page+(if(page=="reader"||page=="detail")n.book?.id?:"" else "")){
                        when(page){
                            "reader"->Reader(n.book!!)
                            "detail"->Detail(n.book!!)
                            "about"->About()
                            "catalog"->Catalog()
                            "admin"->Dashboard()
                            "tab0"->Home()
                            "tab1"->Shelf{importFile.launch(arrayOf("application/pdf","text/plain"))}
                            "tab2"->Community()
                            "tab3"->Challenges()
                            else->Account()
                        }
                    }
                    }
                    if(s.busy)LinearProgressIndicator(fill)
                }
            }
        }
        AnimatedVisibility(opening,exit=fadeOut(tween(320))+scaleOut(targetScale=1.045f)){
            Column(Modifier.fillMaxSize().background(Paper).clickable{opening=false},horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center){
                Brand(198)
                Label("نقرأ معًا، ونرتقي مع كل صفحة",17,Teal,true)
                Spacer(Modifier.height(24.dp))
                LinearProgressIndicator(Modifier.width(100.dp),color=Gold,trackColor=Mist)
            }
        }
        when(n.dialog){
            "goal"->Goal()
            "timer"->Timer()
            "note"->Note(n.book!!)
            "delete"->DeleteAccount()
            "conflict"->Conflict()
        }
    }
}

@Composable fun Home() {
    val s=lib;val n=nav
    val last=s.find(s.str("last"))
    Column(fill.verticalScroll(rememberScrollState()).padding(horizontal=19.dp),verticalArrangement=Arrangement.spacedBy(13.dp)) {
        Row(fill.padding(top=3.dp),verticalAlignment=Alignment.CenterVertically) {
            Box(Modifier.clickable{n.overlay="about"}){Brand(81)}
            Column(Modifier.weight(1f)) {
                Label(if(s.logged)"أهلًا، ${s.name}" else "أهلًا بك يا قارئ",20,Ink,true,lines=1)
                Label(s.day.format(DateTimeFormatter.ofPattern("EEEE، d MMMM",Locale("ar"))).let{ar(it)},13,Muted)
            }
            Glyph(O.Search,"ابحث عن كتاب"){n.overlay="catalog"}
            Spacer(Modifier.width(9.dp))
            Glyph(O.BookmarkBorder,"كتبي المحفوظة"){n.go(1,1)}
        }
        Box(fill.clip(RoundedCornerShape(24.dp)).background(Teal)) {
            Image(painterResource(R.drawable.hero),null,Modifier.matchParentSize(),contentScale=ContentScale.FillBounds)
            Column(Modifier.fillMaxWidth(.53f).heightIn(min=179.dp).padding(start=18.dp,end=5.dp,top=13.dp,bottom=14.dp),
                verticalArrangement=Arrangement.spacedBy(9.dp,Alignment.CenterVertically)) {
                Row(Modifier.clickable{n.dialog="goal"},verticalAlignment=Alignment.CenterVertically) {
                    Label("وِرد اليوم",21,Paper,true);Spacer(Modifier.width(9.dp));Icon(O.Tune,"تعديل الهدف",Modifier.size(18.dp),Honey)
                }
                Label("${ar(s.minutes)} من ${ar(s.goal)} دقيقة",15,Paper)
                val amount by animateFloatAsState((s.minutes.toFloat()/s.goal).coerceIn(0f,1f),tween(700),label="ورد")
                Meter(amount,Honey,Paper.copy(.25f))
                Spacer(Modifier.height(1.dp))
                Row(Modifier.clip(CircleShape).background(Honey).clickable{n.dialog="timer"}.padding(horizontal=15.dp,vertical=9.dp),
                    verticalAlignment=Alignment.CenterVertically) {
                    Icon(F.PlayArrow,null,Modifier.size(21.dp),Ink);Spacer(Modifier.width(4.dp));Label("ابدأ جلسة",15,Ink,true)
                }
            }
        }
        Row(fill.clip(round).border(1.dp,Line,round).clickable{n.go(3)}.padding(vertical=13.dp),verticalAlignment=Alignment.CenterVertically){
            Stat(O.LocalFireDepartment,"${ar(s.streak)} أيام","تتابع القراءة")
            VerticalDivider(Modifier.height(29.dp),color=Line)
            Stat(O.Schedule,"${ar(s.week)} د","آخر ٧ أيام")
            VerticalDivider(Modifier.height(29.dp),color=Line)
            Stat(O.Verified,"${ar(s.finished)}","كتب أتممتها")
        }
        if(last!=null){
            Head("تابع القراءة")
            BookRow(last,true)
        }
        if(last!=null)ForYou()
        Head("قراءات قصيرة","كل الكتب"){n.go(1)}
        Row(fill,Arrangement.spacedBy(15.dp)){
            s.books.take(3).forEach { b->
                Column(Modifier.weight(1f).clickable{n.detail(b)},horizontalAlignment=Alignment.CenterHorizontally) {
                    Cover(b,fill)
                    Spacer(Modifier.height(7.dp))
                    Label(b.title,14,Ink,true,lines=1)
                    Label("${ar(b.pages.size)} صفحات",12,Muted)
                }
            }
        }
        Portal()
        if(last==null)ForYou()
        Head("من المبادرة","عن وقتي ثمين"){n.overlay="about"}
        Monthly()
        Upcoming()
        Spacer(Modifier.height(15.dp))
    }
}
@Composable fun RowScope.Stat(icon:ImageVector,value:String,label:String) {
    Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Icon(icon,null,Modifier.size(21.dp),if(icon==O.Schedule)Aqua else Gold)
            Spacer(Modifier.width(5.dp));Label(value,16,Ink,true)
        }
        Label(label,12,Muted)
    }
}
@Composable fun Monthly() {
    val n=nav;val s=lib;val b=s.selection
    Row(fill.clip(round).background(Mist).clickable{n.detail(b)}.padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=gap){
        Cover(b,Modifier.width(61.dp))
        Column(Modifier.weight(1f)){
            Label("كتاب الشهر  •  "+if(s.period=="2026-11")"نوفمبر ٢٠٢٦" else ar(s.period),13,Teal,true)
            Label(b.title,19,Ink,true)
            Label("${b.author}   ·   ${ar(s.parts)} أوراد",13,Muted)
        }
        Icon(O.ChevronLeft,null,tint=Teal)
    }
}
