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

import android.os.SystemClock
import kotlin.math.roundToInt

@Composable fun Popup(title:String,close:()->Unit,content:@Composable ColumnScope.()->Unit){
    Dialog(onDismissRequest=close) {
        Column(fill.background(Paper,round).verticalScroll(rememberScrollState()).padding(18.dp),gap) {
            Row(fill,verticalAlignment=Alignment.CenterVertically) {
                Label(title,19,Ink,true,Modifier.weight(1f))
                IconButton(close){ Icon(O.Close,"إغلاق") }
            }
            content()
        }
    }
}
@Composable fun Note(b:Book) {
    val n=nav;val s=lib
    var text by remember{ mutableStateOf(s.str("note-"+b.id)) }
    Popup("فوائدي الخاصة",{n.dialog=""}){
        Label(b.title,16,Teal,true)
        if(s.int("total-"+b.id)>0)TextButton({
            text=(text+"\nص "+ar(s.int("pos-"+b.id)+1)+"  •  ").trimStart().take(2500)
        }){Label("أضف رقم الصفحة الحالية",14,Teal)}
        Field(text,"ماذا تعلّمت؟",2500,multi=true){text=it}
        Action("حفظ",O.Done){s.note(b,text);n.dialog=""}
    }
}
@Composable fun Goal() {
    val s=lib;val n=nav
    var goal by remember{mutableIntStateOf(s.goal)}
    Popup("هدفي اليومي",{n.dialog=""}){
        Label("${ar(goal)} دقيقة",26,Teal,true)
        Slider(goal.toFloat(),{goal=(it/5).roundToInt()*5},valueRange=5f..120f,steps=22)
        Action("اعتماد الهدف"){s.set("goal",goal);n.dialog=""}
    }
}
@Composable fun Timer(){
    val n=nav;val s=lib
    var start by remember{mutableLongStateOf(SystemClock.elapsedRealtime())}
    var elapsed by remember{mutableLongStateOf(0L)}
    var pause by remember{mutableStateOf(false)}
    var manual by remember{mutableStateOf(false)}
    var mins by remember{mutableStateOf("")}
    var warn by remember{mutableStateOf(false)}
    LaunchedEffect(pause,manual){
        if(!pause&&!manual)while(true){elapsed=SystemClock.elapsedRealtime()-start;delay(250)}
    }
    fun close(){if(elapsed>10000&&!warn)warn=true else n.dialog=""}
    Popup("جلسة قراءة حرّة",{close()}) {
        if(warn){
            Label("إنهاء الجلسة دون تسجيل الوقت؟")
            Action("متابعة الجلسة"){warn=false}
            Action("تجاهل الوقت",light=true){n.dialog=""}
        }else{
            Choices(listOf("المؤقّت","تسجيل يدوي"),if(manual)1 else 0){
                if(it==0&&manual)start=SystemClock.elapsedRealtime()-elapsed
                manual=it==1
            }
            n.book?.let{Label(it.title,16,Muted)}
            val count=if(manual)mins.toIntOrNull()?:0 else (elapsed/60000).toInt()
            if(manual) Field(mins,"عدد الدقائق، من ١ إلى ١٨٠",3,keyboard=KeyboardType.Number){mins=it.filter(Char::isDigit)}
            else{
                Box(fill.height(185.dp),contentAlignment=Alignment.Center){
                    CircularProgressIndicator((elapsed/(60000f*s.goal)).coerceIn(0f,1f),Modifier.size(175.dp),Teal,9.dp,trackColor=Mist)
                    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                        Label(ar("%02d:%02d".format(elapsed/60000,elapsed/1000%60)),35,Ink,true)
                    }
                }
                Label("تُحتسب الدقائق المكتملة. أبقِ الجلسة مفتوحة أثناء القراءة.",13,Muted)
                Action(if(pause)"استئناف" else "إيقاف مؤقّت",if(pause)O.PlayArrow else O.Pause,light=true){
                    if(pause)start=SystemClock.elapsedRealtime()-elapsed
                    pause=!pause
                }
            }
            Action("تسجيل ${ar(count)} د",O.Done,enabled=count in 1..180){s.log(count,n.book);n.dialog=""}
        }
    }
}

@Composable fun Challenges(){
    val s=lib;val n=nav
    Page("التحديات",extra={Glyph(O.Tune,"الهدف"){n.dialog="goal"}}) {
        Panel(color=Mist){
            Label("إيقاع الأسبوع",18,Ink,true)
            Row(fill,Arrangement.SpaceEvenly){
                (6L downTo 0L).forEach { ago->
                    val date=s.day.minusDays(ago);val m=s.int("min-$date")
                    Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(7.dp)){
                        Box(Modifier.size(32.dp).background(Paper,CircleShape),contentAlignment=Alignment.Center){
                            CircularProgressIndicator((m.toFloat()/s.goal).coerceIn(0f,1f),Modifier.size(32.dp),if(m>=s.goal)Gold else Teal,3.dp,trackColor=Line)
                            Label(ar(date.dayOfMonth),12,Ink,true)
                        }
                        Label(ar(m)+"د",11,Muted)
                    }
                }
            }
            Action("سجّل وقت القراءة",O.Timer){n.dialog="timer"}
        }
        ProgressJourney()
        Head("أوسمة القراءة")
        Panel {
            Badge("خطوتك الأولى",O.AutoStories,s.finished,1,"كتاب")
            Badge("موعد لا يفوت",O.LocalFireDepartment,s.streak,3,"أيام متتالية")
            Badge("ساعة بين الكتب",O.Schedule,s.week,60,"دقيقة في ٧ أيام")
            Badge("صيّاد الفوائد",O.EditNote,s.all.count{s.str("note-"+it.id)!=""},3,"كتب بفوائد")
            Badge("رحّالة المكتبات",O.Public,s.all.count{it.pdf&&s.int("total-"+it.id)>0},5,"كتب رقمية")
        }
        Head("مسابقة اليوم")
        if(s.logged)Quiz() else Connect()
    }
}
@Composable fun Badge(title:String,icon:ImageVector,progress:Int,target:Int,unit:String){
    Row(fill,verticalAlignment=Alignment.CenterVertically,horizontalArrangement=gap) {
        Icon(icon,null,Modifier.size(45.dp).background(if(progress>=target)Honey else Mist,CircleShape).padding(10.dp),Ink)
        Column(Modifier.weight(1f),Arrangement.spacedBy(4.dp)){
            Label(title,15,Ink,true)
            Meter(progress.toFloat()/target,if(progress>=target)Gold else Teal)
            Label(if(progress>=target)"نلت الوسام" else "${ar(progress)} من ${ar(target)} $unit",12,Muted)
        }
    }
}
@Composable fun Quiz(){
    val s=lib
    var quiz by remember{mutableStateOf<JSONObject?>(null)}
    var failed by remember{mutableStateOf(false)}
    var attempt by remember{mutableIntStateOf(0)}
    LaunchedEffect(attempt){
        failed=false
        try { quiz=request("quiz",token=s.token) } catch(_:Exception){failed=true}
    }
    if(failed)Action("حاول مرة أخرى"){attempt++}
    else if(quiz==null)LinearProgressIndicator(fill)
    quiz?.let{ q->
        Panel {
            Label("محاولة واحدة كل يوم بتوقيت عمّان. يظهر اسمك في الترتيب عند الفوز.",13,Muted)
            Label(q.getString("question"),18,Ink,true)
            val score=q.getInt("score")
            val opts=q.getJSONArray("options")
            if(score<0) (0..2).forEach{i->
                Action(opts.getString(i),light=true,enabled=!s.busy){
                    s.runTask{quiz=request("quiz",obj("day" to q.getString("day"),"answer" to i),s.token)}
                }
            } else Label(if(score>0)"أحسنت، ربحت ١٠ نقاط!" else "الإجابة الصحيحة هي "+opts.getString(q.getInt("correct")),17,Teal,true)
        }
        Head("المتصدرون خلال ٧ أيام")
        val board=arr(q.optJSONArray("board"))
        if(board.isEmpty())Label("لم تُسجّل نقاط بعد.",14,Muted)
        board.forEachIndexed { i,row->
            Row(fill,verticalAlignment=Alignment.CenterVertically){
                Label(ar(i+1)+"   "+row.getString("name"),16,Ink,true,Modifier.weight(1f))
                Label(ar(row.getInt("points"))+" نقطة",14,Teal,true)
            }
        }
    }
}
@Composable fun Account(){
    val s=lib;val n=nav
    Page("حسابي"){
        if(s.logged){
            Panel(color=Mist){
                Label(s.name,22,Ink,true)
                Label(s.status,14,Teal)
                Action("مزامنة الآن",O.Sync,enabled=!s.busy){s.runTask{s.sync()}}
                if(s.conflict) Action("مراجعة التعارض",light=true){n.dialog="conflict"}
            }
            if(s.admin)Action("لوحة إدارة المبادرة",O.AdminPanelSettings){n.overlay="admin"}
            Label("عند الخروج تبقى مكتبة الحساب محفوظة على الجهاز. الملف المستورد نفسه لا ينتقل إلى أجهزتك الأخرى.",14,Muted)
            Action("تسجيل الخروج",O.Logout,light=true,enabled=!s.busy){s.runTask{s.leave();n.go(0)}}
            if(!s.admin)TextButton({n.dialog="delete"}){Label("حذف الحساب والبيانات",14,Color(0xff994541))}
        }else{
            var register by remember{mutableStateOf(true)}
            var phone by remember{mutableStateOf(false)}
            var name by remember{mutableStateOf("")}
            var identifier by remember{mutableStateOf("")}
            var password by remember{mutableStateOf("")}
            Choices(listOf("حساب جديد","تسجيل الدخول"),if(register)0 else 1){register=it==0}
            Panel{
                Choices(listOf("البريد الإلكتروني","رقم الهاتف"),if(phone)1 else 0){phone=it==1;identifier=""}
                if(register)Field(name,"الاسم الظاهر للقرّاء",32){name=it}
                Field(identifier,if(phone)"الرقم مع رمز الدولة ‎+962" else "بريدك الإلكتروني",keyboard=if(phone)KeyboardType.Phone else KeyboardType.Email){identifier=it}
                Field(password,"كلمة المرور • ١٢ حرفًا على الأقل",128,secret=true){password=it}
                if(register)Label("يُستخدم الهاتف أو البريد للدخول بكلمة مرور دون إثبات الملكية. لا تتوفر استعادة كلمة المرور بعد. مكتبة الضيف تظل منفصلة.",13,Muted)
                Action(if(register)"أنشئ حسابي" else "دخول",enabled=!s.busy&&identifier.isNotBlank()&&password.trim().length>=12&&(!register||name.trim().length>1)){
                    s.runTask {
                        s.auth(if(register)"register" else "login",obj("identifier" to identifier,"name" to name,"password" to password))
                        password="";n.go(0)
                    }
                }
            }
            Label("تُحفظ بيانات مكتبة الحساب وملاحظاتها في Cloudflare. لا تُشارك الملاحظات إلا إذا كتبتها بنفسك في مجلس القرّاء.",13,Muted)
        }
        Action("عن وقتي ثمين",O.Info,light=true){n.overlay="about"}
        Action("ضبط هدف القراءة",O.Tune,light=true){n.dialog="goal"}
    }
}
@Composable fun DeleteAccount(){
    val n=nav;val s=lib
    var pwd by remember{mutableStateOf("")}
    Popup("حذف الحساب نهائيًا",{n.dialog=""}){
        Label("ستُحذف مكتبة هذا الحساب ومشاركاته ونقاطه على الخادم ونسخ كتبه على هذا الجهاز. لا يمكن التراجع.")
        Field(pwd,"أكّد كلمة المرور",128,secret=true){pwd=it}
        Action("حذف نهائي",enabled=pwd.isNotBlank()&&!s.busy){s.runTask{s.leave(pwd);n.go(0)}}
    }
}
@Composable fun Conflict(){
    val n=nav;val s=lib
    Popup("تعارض في المزامنة",{n.dialog=""}){
        Label("سيؤدي تحميل النسخة الأحدث إلى استبدال تغييراتك المحلية غير المرفوعة. احفظ ملاحظاتك قبل المتابعة.")
        Action("استبدال المحلية بنسخة الخادم"){s.runTask{s.sync(true);n.dialog=""}}
        Action("الاحتفاظ بالمحلية دون رفع",light=true){n.dialog=""}
    }
}
