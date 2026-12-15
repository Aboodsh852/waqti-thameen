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

import java.time.LocalDate
import androidx.compose.ui.text.input.KeyboardType

@Composable fun Upcoming() {
    val s=lib
    val next=s.nextPlan?:return
    Panel(color=Color(0xffFFF8E6)){
        Label("قراءتنا التالية  ·  "+ar(next.getString("start")),14,Teal,true)
        Label(next.getString("title"),19,Ink,true)
        Label(next.getString("author")+"   •   "+ar(next.getInt("parts"))+" أوراد",14,Muted)
    }
}

@Composable fun PlanReader(b:Book){
    val s=lib;val n=nav
    val plan=s.currentPlan
    val days=arr(plan.optJSONArray("days"))
    val k="part-"+b.id
    val count=s.int(k).coerceIn(0,s.parts)
    val next=days.getOrNull(count)
    val pdf=s.byCode(plan.optString("pdf_id"))
    var full by remember{mutableStateOf(false)}
    Panel {
        Head(if(count==s.parts)"اكتملت الرحلة" else "أوراد كتاب الشهر")
        Label("${ar(s.period)}  ·  ${ar(count)} من ${ar(s.parts)} أوراد",14,Muted)
        Meter(count.toFloat()/s.parts)
        if(next!=null){
            Label("الورد ${ar(count+1)}  ·  "+ar(next.getString("day")),17,Teal,true)
            Label("من صفحة ${ar(next.getInt("from"))} إلى ${ar(next.getInt("to"))}")
            if(pdf!=null)Action("اقرأ وردك الآن",O.MenuBook){
                val start=next.getInt("from")-1
                val old=s.int("pos-"+pdf.id)
                val page=if(old in start until next.getInt("to"))old else start
                s.set("pos-"+pdf.id,page)
                n.origin="";n.detail(pdf);n.read(pdf)
            }
        }
        if(days.isNotEmpty()){
            TextButton({full=!full}){Label(if(full)"طيّ الجدول" else "عرض خطة القراءة كاملة",14,Teal,true)}
            AnimatedVisibility(full) {
                Column(fill,Arrangement.spacedBy(5.dp)){
                    days.forEachIndexed{i,d->
                        Row(fill.padding(vertical=4.dp),verticalAlignment=Alignment.CenterVertically){
                            Icon(if(i<count)F.CheckCircle else O.RadioButtonUnchecked,null,Modifier.size(18.dp),if(i<count)Teal else Muted)
                            Label(ar(d.getString("day")),13,Muted,mod=Modifier.weight(1f).padding(horizontal=6.dp))
                            Label("ص ${ar(d.getInt("from"))} – ${ar(d.getInt("to"))}",14,Ink,true)
                        }
                    }
                }
            }
        }else Label("هذه قراءة من الأرشيف. ثبّت إتمام كل ورد من نسختك الخاصة.",14,Muted)
        if(plan.optString("prompt").isNotBlank())Label("سؤال المجلس  •  "+plan.getString("prompt"),16,Ink,true)
        if(count<s.parts)Action("أتممت الورد ${ar(count+1)}",O.Done){
            s.set(k,count+1)
            if(count+1==s.parts){s.set("done-"+b.id,true);s.notice="مبارك إتمام الكتاب!"}
            else s.notice="ورد جديد في رصيدك"
        }
        if(count>0)TextButton({s.set(k,count-1);s.set("done-"+b.id,false)}){Label("تراجع عن آخر ورد",14,Teal)}
    }
}

@Composable fun ProgressJourney() {
    val s=lib
    val mins=s.data.keys().asSequence().filter{it.startsWith("min-")}.sumOf{s.int(it)}
    val thresholds=listOf(0,30,120,300,600,1200,3000,6000)
    val titles=listOf("فاتح الصفحة","رفيق الحرف","مستكشف الرفوف","صائد الحكايات","رحّالة الكتب","أمين المكتبة","سفير القراءة","صاحب الأثر")
    val level=thresholds.indexOfLast{mins>=it}.coerceAtLeast(0)
    val prize=thresholds.getOrNull(level+1)
    Panel(color=Ink) {
        Row(fill,verticalAlignment=Alignment.CenterVertically){
            Column(Modifier.weight(1f)){
                Label("رحلتك  •  المستوى ${ar(level+1)}",13,Honey,true)
                Label(titles[level],23,Paper,true)
            }
            Icon(O.MilitaryTech,null,Modifier.size(55.dp),Honey)
        }
        Label("${ar(mins/60)} ساعة و${ar(mins%60)} دقيقة منذ البداية",14,Paper)
        if(prize!=null){
            val start=thresholds[level]
            val pct by animateFloatAsState((mins-start).toFloat()/(prize-start),tween(780),label="progress")
            Meter(pct,Honey,Paper.copy(.23f))
            Label("تبقّى ${ar(prize-mins)} د لتصل إلى «${titles[level+1]}»",13,Honey)
        }
    }
    val days=(27 downTo 0).map{s.int("min-"+s.day.minusDays(it.toLong()))}
    Panel{
        Label("أثر القراءة في ٢٨ يومًا",17,Ink,true)
        days.chunked(14).forEach { line->
            Row(fill,horizontalArrangement=Arrangement.spacedBy(4.dp)){
                line.forEach{v->Box(Modifier.weight(1f).aspectRatio(1f).background(when{
                    v==0->Line
                    v>=s.goal->Teal
                    else->Aqua.copy(.25f+.5f*(v.toFloat()/s.goal))
                },RoundedCornerShape(4.dp)))}
            }
        }
        Label("قرأتَ في ${ar(days.count{it>0})} يومًا  ·  حقّقت هدفك ${ar(days.count{it>=s.goal})} مرة",13,Muted)
    }
}

@Composable fun Dashboard(){
    val s=lib;val n=nav
    var update by remember{mutableIntStateOf(0)}
    var data by remember{mutableStateOf<JSONObject?>(null)}
    var error by remember{mutableStateOf("")}
    var tab by remember{mutableIntStateOf(if(n.planBook==null)0 else 1)}
    var confirm by remember{mutableStateOf<JSONObject?>(null)}
    var path by remember{mutableStateOf("")}
    var title by remember{mutableStateOf("")}
    fun ask(text:String,endpoint:String,input:JSONObject){
        title=text;path=endpoint;confirm=input
    }
    LaunchedEffect(update) {
        if(!s.admin)return@LaunchedEffect
        error=""
        try {data=request("admin",token=s.token)}
        catch(e:Exception){error=message(e)}
    }
    Page("إدارة المبادرة",true,{Glyph(O.Refresh,"تحديث"){update++}}){
        if(!s.admin)Label("هذه المساحة مخصّصة لمدير المبادرة.")
        else if(error!=""){Label(error);Action("إعادة المحاولة"){update++}}
        else if(data==null)LoadingRow("نحضّر لوحة الإدارة")
        else data?.let{ j->
            Choices(listOf("الإحصائيات","كتاب جديد","الخطط","البلاغات"),tab){tab=it}
            when(tab){
                0->{
                    val metrics=j.getJSONObject("metrics")
                    val tiles=listOf("members" to "الحسابات","active" to "قرّاء خلال أسبوع","minutes" to "دقائق مسجّلة","completed" to "إتمامات الكتب","books" to "كتب فُتحت","answers" to "إجابات اليوم","posts" to "المشاركات","reports" to "البلاغات")
                    tiles.chunked(2).forEach{line->
                        Row(fill,horizontalArrangement=gap){
                            line.forEach{(k,v)->Panel(Modifier.weight(1f),Mist){
                                Label(ar(metrics.optLong(k)),24,Teal,true)
                                Label(v,13,Ink)
                            }}
                        }
                    }
                    val quiz=arr(j.optJSONArray("quiz"))
                    val today=LocalDate.parse(j.getString("today"))
                    Panel{
                        Label("المشاركة في مسابقة الأسبوع",16,Ink,true)
                        val high=quiz.maxOfOrNull{it.optInt("count")}?.coerceAtLeast(1)?:1
                        (6L downTo 0L).forEach{i->
                            val d=today.minusDays(i).toString()
                            val count=quiz.find{it.optString("day")==d}?.optInt("count")?:0
                            Row(fill,verticalAlignment=Alignment.CenterVertically,horizontalArrangement=gap){
                                Label(ar(d.takeLast(5)),13,Muted)
                                Box(Modifier.weight(1f)){Meter(count.toFloat()/high)}
                                Label(ar(count),14,Teal,true)
                            }
                        }
                    }
                    Label("تُحتسب القراءة من آخر مزامنة للحسابات. يُحسب العنوان مرة لكل قارئ. لا تعرض اللوحة أسماء القرّاء أو ملاحظاتهم الخاصة.",13,Muted)
                }
                1->PlanForm(j.getString("today")){payload->ask("نشر الجدول للقرّاء؟ يبدأ تلقائيًا في موعده، ويثبت بعد البداية.","admin/plan",payload)}
                2->{
                    Monthly()
                    val plans=arr(j.optJSONArray("plans"))
                    if(plans.isEmpty())Label("لا توجد خطط جديدة بعد.")
                    plans.forEach{p->Panel{
                        Label(p.getString("title"),17,Ink,true)
                        Label("${ar(p.getString("start"))}   ·   ${ar(p.getInt("parts"))} أيام")
                        Label("صفحات ${ar(p.getInt("first_page"))} – ${ar(p.getInt("last_page"))}")
                        if(p.getString("start")>j.getString("today"))Action("إلغاء الخطة القادمة",light=true){
                            ask("إلغاء خطة «${p.getString("title")}»؟","admin/cancel",obj("id" to p.getString("id")))
                        }
                    }}
                }
                else->{
                    val flags=arr(j.optJSONArray("flags"))
                    if(flags.isEmpty())Label("لا توجد بلاغات تنتظر المراجعة.",15,Muted)
                    flags.forEach{p->Panel{
                        Label(p.getString("title"),16,Teal,true)
                        Label(p.getString("body"))
                        Label("${ar(p.getInt("flags"))} بلاغات")
                        listOf("keep" to "إبقاء المشاركة","remove" to "حذف المشاركة").forEach{(op,caption)->
                            Action(caption,light=op=="keep"){ask("$caption؟","admin/moderate",obj("id" to p.getString("id"),"action" to op))}
                        }
                    }}
                }
            }
        }
    }
    confirm?.let{payload->
        Popup("تأكيد الإجراء",{confirm=null}){
            Label(title)
            Action("تأكيد",enabled=!s.busy){
                s.runTask {
                    confirm=null
                    request(path,payload,s.token)
                    if(path=="admin/plan"){n.planBook=null;tab=2}
                    update++;s.notice="حُفظ التغيير"
                    s.club()
                }
            }
        }
    }
}

@Composable fun PlanForm(today:String,publish:(JSONObject)->Unit){
    val s=lib;val n=nav
    val book=n.planBook
    var title by rememberSaveable{mutableStateOf(book?.title.orEmpty())}
    var author by rememberSaveable{mutableStateOf(book?.author?.takeIf{it!=book.topic}.orEmpty())}
    var start by rememberSaveable{mutableStateOf(LocalDate.parse(today).plusDays(1).toString())}
    var from by rememberSaveable{mutableStateOf("1")}
    var to by rememberSaveable{mutableStateOf(book?.let{s.int("total-"+it.id).takeIf{v->v>0}?.toString()}.orEmpty())}
    var days by rememberSaveable{mutableStateOf("7")}
    var prompt by rememberSaveable{mutableStateOf("")}
    val a=from.toIntOrNull()?:0;val b=to.toIntOrNull()?:0;val d=days.toIntOrNull()?:0
    val date=runCatching{LocalDate.parse(start)}.getOrNull()
    val valid=a>=1&&b in a..100000&&d in 1..minOf(60,b-a+1)&&date!=null&&start>=today
    Panel{
        if(book!=null)Label("ملف مرتبط من ${book.publisher}. أدخل أرقام الصفحات بحسب عدّاد ملف PDF.",14,Teal)
        else Action("اختر ملفًا من مكتبة PDF",O.LibraryBooks,light=true){n.overlay="catalog"}
        Field(title,"عنوان الكتاب",140){title=it}
        Field(author,"المؤلف",110){author=it}
        Field(start,"تاريخ البداية YYYY-MM-DD",10,keyboard=KeyboardType.Ascii){start=it}
        Row(fill,horizontalArrangement=gap){
            Box(Modifier.weight(1f)){Field(from,"أول صفحة",6,keyboard=KeyboardType.Number){from=it}}
            Box(Modifier.weight(1f)){Field(to,"آخر صفحة",6,keyboard=KeyboardType.Number){to=it}}
        }
        Field(days,"عدد الأيام، حتى ٦٠",2,keyboard=KeyboardType.Number){days=it}
        Field(prompt,"سؤال المجلس (اختياري)",300,multi=true){prompt=it}
    }
    if(valid&&date!=null){
        Panel(color=Mist) {
            Label("معاينة الخطة  •  ${ar(b-a+1)} صفحة",16,Ink,true)
            repeat(d){i->
                val first=a+i*(b-a+1)/d
                val last=a+(i+1)*(b-a+1)/d-1
                Label("${ar(date.plusDays(i.toLong()))}     ص ${ar(first)} – ${ar(last)}",14,Ink)
            }
        }
    }
    Action("اعتماد الخطة",O.EventAvailable,enabled=valid&&title.isNotBlank()&&author.isNotBlank()&&!s.busy){
        publish(obj("title" to title,"author" to author,"start" to start,"first" to a,"last" to b,"parts" to d,"prompt" to prompt,"pdf_id" to book?.id.orEmpty()))
    }
}
