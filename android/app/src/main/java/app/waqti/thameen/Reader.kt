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

import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.gestures.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import java.io.File
import android.os.SystemClock
import androidx.lifecycle.*
import androidx.compose.ui.platform.LocalLifecycleOwner

@Composable fun Reader(book:Book){
    val s=lib;val n=nav
    val owner=LocalLifecycleOwner.current
    var page by rememberSaveable{mutableIntStateOf(s.int("pos-"+book.id))}
    var pages by remember{mutableStateOf(book.pages)}
    var pdf by remember{mutableStateOf<File?>(null)}
    var count by remember{mutableIntStateOf(pages.size)}
    var error by remember{mutableStateOf("")}
    var attempt by remember{mutableIntStateOf(0)}
    var tools by remember{mutableStateOf(false)}
    var jump by remember{mutableStateOf(false)}
    var quiet by remember{mutableStateOf(false)}
    val night=s.int("paper")==2
    val bg=when(s.int("paper")){1->Color(0xffFCF3DD);2->Color(0xff10272C);else->Paper}
    val fg=if(night)Color(0xffDEEAE7) else Ink
    val font=s.int("font",24).coerceIn(18,36)
    val mark=s.int("mark-"+book.id,-1)
    LaunchedEffect(attempt) {
        error=""
        try {
            if(book.pdf){
                val f=s.content(book)
                count=withContext(Dispatchers.IO) {PdfRenderer(ParcelFileDescriptor.open(f,ParcelFileDescriptor.MODE_READ_ONLY)).use{it.pageCount}}
                pdf=f
            }else if(book.local){
                val f=s.content(book)
                pages=withContext(Dispatchers.IO){
                    f.readText().chunked(1100).map{it.trim()}.filter{it.isNotEmpty()}
                }
                count=pages.size
            }
            if(count<1)throw ServiceError("file")
            page=page.coerceIn(0,count-1)
        }catch(e:Exception){error=if(book.local) "تعذّر فتح الملف على الجهاز. استورده من المكتبة بصيغة PDF غير محمية أو TXT." else message(e)}
    }
    LaunchedEffect(count,page){if(page in 0 until count)s.position(book,page,count)}
    var seconds by rememberSaveable{mutableIntStateOf(0)}
    LaunchedEffect(owner,count,error) {
        if(count>0&&error=="")owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while(isActive){delay(1000);seconds++
                if(seconds>=60){seconds=0;s.log(1,book);s.notice=""}
            }
        }
    }
    Column(Modifier.fillMaxSize().background(bg)){
        if(!quiet) Row(fill.padding(horizontal=8.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically){
            IconButton({n.back()}){Icon(O.ArrowForward,"عودة",tint=fg)}
            Label(book.title,17,fg,true,Modifier.weight(1f),1)
            IconButton({s.set("mark-"+book.id,if(page==mark)-1 else page)}){Icon(if(page==mark)F.Bookmark else O.BookmarkBorder,"فاصل",tint=if(page==mark)Gold else fg)}
            IconButton({n.dialog="note"}){Icon(O.EditNote,"فائدة",tint=fg)}
            IconButton({tools=true}){Icon(O.Tune,"إعدادات",tint=fg)}
        }
        Meter((page+1f)/count.coerceAtLeast(1),if(night)Gold else Teal,if(night)Muted else Line)
        Box(Modifier.weight(1f).fillMaxWidth(),contentAlignment=Alignment.Center){
            when {
                error!=""->Column(Modifier.padding(20.dp),gap){
                    Label(error,15,fg)
                    Action("أعد المحاولة"){attempt++}
                }
                count==0->CircularProgressIndicator()
                book.pdf->pdf?.let{key(page){PdfPage(it,page,night)}}
                page in pages.indices->key(page){
                    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(25.dp,24.dp,25.dp,38.dp)) {
                        if(page==0){
                            Text(book.title,fontSize=34.sp,fontFamily=Script,color=fg,modifier=fill,textAlign=TextAlign.Center)
                            Label("◆",14,Gold,true,fill,center=true)
                            Spacer(Modifier.height(25.dp))
                        }
                        SelectionContainer{
                            Text(pages[page],fontFamily=if(s.int("face")==0)Script else Plex,fontSize=font.sp,lineHeight=(font*1.92f).sp,color=fg,
                                textAlign=TextAlign.Start,style=TextStyle(textDirection=TextDirection.ContentOrRtl))
                        }
                    }
                }
            }
        }
        if(count>0) Row(fill.padding(horizontal=12.dp,vertical=5.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.SpaceBetween){
            IconButton({page--},enabled=page>0){Icon(O.ChevronRight,"السابق",tint=if(page>0)fg else Muted)}
            Label("${ar(page+1)} / ${ar(count)}",15,fg,true,Modifier.clickable{jump=true}.padding(10.dp))
            IconButton({quiet=!quiet}){Icon(if(quiet)O.FullscreenExit else O.Fullscreen,"التركيز",tint=fg)}
            if(page+1<count)Glyph(O.ChevronLeft,"التالي"){page++}
            else TextButton({s.set("done-"+book.id,true);n.back();s.notice="أتممت ${book.title}"}){Label("أتممت",14,if(night)Honey else Teal,true)}
        }
    }
    if(tools)Popup("راحة القراءة",{tools=false}){
        Choices(listOf("أبيض","ورقي","ليلي"),s.int("paper")){s.set("paper",it)}
        if(!book.pdf){
            Choices(listOf("أميري","بلكس"),s.int("face")){s.set("face",it)}
            Label("حجم الخط  ${ar(font)}")
            Slider(font.toFloat(),{s.set("font",it.toInt())},valueRange=18f..36f,steps=8)
        }else Label("باعد بين إصبعَيك لتكبير الصفحة، واسحب للتنقّل داخلها.")
        Label("تُسجّل كل دقيقة مكتملة أثناء فتح القارئ ضمن وِردك.",14,Muted)
        if(mark in 0 until count)Action("انتقل إلى الفاصل  ·  ${ar(mark+1)}",O.Bookmark){page=mark;tools=false}
        Action("تمّ",light=true){tools=false}
    }
    if(jump)Popup("انتقال إلى صفحة",{jump=false}){
        var p by remember{mutableStateOf("")}
        Field(p,"رقم من ١ إلى ${ar(count)}",6,keyboard=KeyboardType.Number){p=it}
        Action("انتقال",enabled=(p.toIntOrNull()?:0) in 1..count){page=p.toInt()-1;jump=false}
    }
}

@Composable fun PdfPage(f:File,index:Int,night:Boolean){
    var bitmap by remember{mutableStateOf<ImageBitmap?>(null)}
    var fail by remember{mutableStateOf(false)}
    var zoom by remember{mutableFloatStateOf(1f)}
    var offset by remember{mutableStateOf(androidx.compose.ui.geometry.Offset.Zero)}
    LaunchedEffect(f,index) {
        try{
            bitmap=withContext(Dispatchers.IO){
                PdfRenderer(ParcelFileDescriptor.open(f,ParcelFileDescriptor.MODE_READ_ONLY)).use{ r->
                    r.openPage(index).use{p->
                        val scale=2050f/maxOf(p.width,p.height)
                        val b=Bitmap.createBitmap((p.width*scale).toInt().coerceAtLeast(1),(p.height*scale).toInt().coerceAtLeast(1),Bitmap.Config.ARGB_8888)
                        b.eraseColor(android.graphics.Color.WHITE)
                        p.render(b,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        b.asImageBitmap()
                    }
                }
            }
        }catch(_:Exception){fail=true}
    }
    if(fail)Label("تعذّر رسم الصفحة",color=Muted)
    else if(bitmap==null)CircularProgressIndicator()
    else BoxWithConstraints(Modifier.fillMaxSize().clipToBounds()){
        val w=constraints.maxWidth;val h=constraints.maxHeight
        val state=rememberTransformableState{scale,pan,_->
            zoom=(zoom*scale).coerceIn(1f,4f)
            val dx=w*(zoom-1)/2;val dy=h*(zoom-1)/2
            offset=androidx.compose.ui.geometry.Offset((offset.x+pan.x).coerceIn(-dx,dx),(offset.y+pan.y).coerceIn(-dy,dy))
        }
        val invert=ColorMatrix(floatArrayOf(-1f,0f,0f,0f,255f,0f,-1f,0f,0f,255f,0f,0f,-1f,0f,255f,0f,0f,0f,1f,0f))
        Image(bitmap!!,"صفحة "+ar(index+1),Modifier.fillMaxSize().graphicsLayer {scaleX=zoom;scaleY=zoom;translationX=offset.x;translationY=offset.y}
            .transformable(state),contentScale=ContentScale.Fit,colorFilter=if(night)ColorFilter.colorMatrix(invert) else null)
    }
}
