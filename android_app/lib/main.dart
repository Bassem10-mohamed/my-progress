import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const bg=Color(0xFF0B1220), panel=Color(0xFF121D2E), panel2=Color(0xFF1A2940);
const blue=Color(0xFF60A5FA), mint=Color(0xFF43D9C5), muted=Color(0xFF9AABC0);
final notices=FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  Intl.defaultLocale='ar';
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
  await notices.initialize(const InitializationSettings(android:AndroidInitializationSettings('@mipmap/ic_launcher')));
  await notices.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  runApp(const MyProgressApp());
}

class MyProgressApp extends StatelessWidget {
  const MyProgressApp({super.key});
  @override Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,title:'My Progress',
    theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:bg,colorScheme:const ColorScheme.dark(primary:blue,secondary:mint),useMaterial3:true),
    locale:const Locale('ar'),supportedLocales:const [Locale('ar')],
    home:const HomePage());
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState()=>_HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime now=DateTime.now(), planDate=DateUtils.dateOnly(DateTime.now().add(const Duration(days:1)));
  Timer? clockTimer,pomoTimer;
  bool loading=true,pomoRunning=false,isBreak=false;
  Map<String,List<Map<String,dynamic>>> plans={};
  List<Map<String,dynamic>> goals=[];
  Map<String,dynamic> oldRecords={};
  Map<String,bool> incomeReceived={};
  int focusMinutes=25,breakMinutes=5,remainingSeconds=1500;
  int? pomoEndMs;

  String key(DateTime d)=>DateFormat('yyyy-MM-dd').format(d);
  String get planKey=>key(planDate);
  List<Map<String,dynamic>> get plan=>List<Map<String,dynamic>>.from(plans[planKey]??[]);
  String get clock=>DateFormat('hh:mm:ss a','ar').format(now);
  String duration(int s)=>(s~/60).toString().padLeft(2,'0')+':'+(s%60).toString().padLeft(2,'0');
  String newId()=>DateTime.now().microsecondsSinceEpoch.toString();

  @override void initState(){super.initState();
    clockTimer=Timer.periodic(const Duration(seconds:1),(_){if (mounted) { setState(() => now = DateTime.now()); }});
    load();
  }
  @override void dispose(){clockTimer?.cancel();pomoTimer?.cancel();super.dispose();}

  Future<void> load() async {
    final p=await SharedPreferences.getInstance();
    final rp=p.getString('daily_plans_v2');
    if (rp != null) {
      final m = Map<String, dynamic>.from(jsonDecode(rp));
      plans = m.map((k, v) => MapEntry(k, (v as List).map((e) => Map<String, dynamic>.from(e)).toList()));
    }
    final rg=p.getString('my_goals_v1');
    if (rg != null) {
      goals = (jsonDecode(rg) as List).map((e) => Map<String, dynamic>.from(e)).toList();
    }
    final ro=p.getString('my_progress_data_v1');if (ro != null) {
      oldRecords = Map<String, dynamic>.from(jsonDecode(ro));
    }
    final ri=p.getString('weekly_income_received_v1');if (ri != null) {
      incomeReceived = Map<String, bool>.from(jsonDecode(ri));
    }
    focusMinutes=p.getInt('pomodoro_focus_minutes')??25;
    breakMinutes=p.getInt('pomodoro_break_minutes')??5;
    isBreak=p.getBool('pomodoro_is_break')??false;
    remainingSeconds=p.getInt('pomodoro_remaining_seconds')??focusMinutes*60;
    pomoRunning=p.getBool('pomodoro_running')??false;pomoEndMs=p.getInt('pomodoro_end_ms');
    if(pomoRunning&&pomoEndMs!=null){
      remainingSeconds=((pomoEndMs!-DateTime.now().millisecondsSinceEpoch)/1000).ceil();
      if (remainingSeconds <= 0) {
        remainingSeconds = 0;
        pomoRunning = false;
      } else {
        schedulePomoNotice();
        startPomoTicker();
      }
    }
    if (mounted) {
      setState(() => loading = false);
    }
    await schedulePlan();
  }
  Future<void> savePlans() async {final p=await SharedPreferences.getInstance();await p.setString('daily_plans_v2',jsonEncode(plans));}
  Future<void> saveGoals() async {final p=await SharedPreferences.getInstance();await p.setString('my_goals_v1',jsonEncode(goals));}
  Future<void> savePomo() async {
    final p=await SharedPreferences.getInstance();
    await p.setInt('pomodoro_focus_minutes',focusMinutes);await p.setInt('pomodoro_break_minutes',breakMinutes);
    await p.setBool('pomodoro_is_break',isBreak);await p.setInt('pomodoro_remaining_seconds',remainingSeconds);
    await p.setBool('pomodoro_running',pomoRunning);
    if(pomoEndMs==null){await p.remove('pomodoro_end_ms');}else{await p.setInt('pomodoro_end_ms',pomoEndMs!);}
  }

  Future<void> chooseDate() async {
    final d=await showDatePicker(context:context,initialDate:planDate,firstDate:DateUtils.dateOnly(DateTime.now()),lastDate:DateTime(2035));
    if (d != null) { setState(() => planDate = DateUtils.dateOnly(d)); await schedulePlan(); }
  }
  Future<void> editActivity({Map<String,dynamic>? old}) async {
    final title=TextEditingController(text:old?['title'] as String? ?? '');
    final mins=TextEditingController(text:(old?['duration']??30).toString());
    final parts=(old?['start'] as String? ?? '09:00').split(':').map(int.parse).toList();
    TimeOfDay start=TimeOfDay(hour:parts[0],minute:parts[1]);
    String priority=old?['priority'] as String? ?? 'متوسطة';
    final form=GlobalKey<FormState>();
    await showDialog<void>(context:context,builder:(dc)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
      backgroundColor:panel,title:Text(old==null?'إضافة نشاط':'تعديل النشاط'),
      content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(controller:title,decoration:const InputDecoration(labelText:'اسم النشاط'),validator:(v)=>v==null||v.trim().isEmpty?'اكتب اسم النشاط':null),
        TextFormField(controller:mins,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'المدة بالدقائق'),
          validator:(v){final n=int.tryParse(v??'');return n==null||n<1||n>1440?'أدخل مدة من 1 إلى 1440':null;}),
        ListTile(contentPadding:EdgeInsets.zero,title:const Text('وقت البداية'),subtitle:Text(start.format(ctx)),trailing:const Icon(Icons.schedule,color:mint),
          onTap:()async{final t=await showTimePicker(context:ctx,initialTime:start);if (t != null) {
              refresh(() => start = t);
            }}),
        DropdownButtonFormField<String>(value:priority,decoration:const InputDecoration(labelText:'الأولوية'),
          items:const [DropdownMenuItem(value:'عالية',child:Text('عالية')),DropdownMenuItem(value:'متوسطة',child:Text('متوسطة')),DropdownMenuItem(value:'منخفضة',child:Text('منخفضة'))],
          onChanged:(v){if (v != null) {
              refresh(() => priority = v);
            }}),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(dc),child:const Text('إلغاء')),
        FilledButton(onPressed:()async{
          if (!form.currentState!.validate()) {
            return;
          }
          final item=<String,dynamic>{'id':old?['id']??newId(),'title':title.text.trim(),'duration':int.parse(mins.text),
            'start':start.hour.toString().padLeft(2,'0')+':'+start.minute.toString().padLeft(2,'0'),'priority':priority};
          final list=plan;final i=list.indexWhere((e)=>e['id']==old?['id']);
          if(old==null||i<0){list.add(item);}else{list[i]=item;}
          list.sort((a,b)=>(a['start'] as String).compareTo(b['start'] as String));plans[planKey]=list;
          await savePlans();if (mounted) {
            setState(() {});
          }await schedulePlan();if (dc.mounted) {
            Navigator.pop(dc);
          }
        },child:const Text('حفظ')),
      ],
    )));
    title.dispose();mins.dispose();
  }
  Future<void> deleteActivity(String id) async {final list=plan..removeWhere((e)=>e['id']==id);plans[planKey]=list;await savePlans();if (mounted) { setState(() {}); } await schedulePlan();}
  Future<void> schedulePlan() async {
    for(var i=0;i<100;i++){await notices.cancel(20000+i);}
    if (planDate.isBefore(DateUtils.dateOnly(DateTime.now()))) { return; }
    final items=plan;
    for(var i=0;i<items.length&&i<100;i++){
      final t=(items[i]['start'] as String).split(':').map(int.parse).toList();
      final when=DateTime(planDate.year,planDate.month,planDate.day,t[0],t[1]);
      if (!when.isAfter(DateTime.now())) {
        continue;
      }
      await notices.zonedSchedule(20000+i,'موعد نشاطك الآن 🚀','حان وقت: '+(items[i]['title'] as String),
        tz.TZDateTime.from(when,tz.local),
        const NotificationDetails(android:AndroidNotificationDetails('planned_activities','مواعيد الأنشطة',channelDescription:'تذكيرات أنشطتك اليومية',importance:Importance.high,priority:Priority.high)),
        androidScheduleMode:AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> addGoal() async {
    final c=TextEditingController();final form=GlobalKey<FormState>();
    await showDialog<void>(context:context,builder:(dc)=>AlertDialog(backgroundColor:panel,title:const Text('إضافة هدف'),
      content:Form(key:form,child:TextFormField(controller:c,autofocus:true,decoration:const InputDecoration(labelText:'اسم الهدف'),validator:(v)=>v==null||v.trim().isEmpty?'اكتب الهدف':null)),
      actions:[TextButton(onPressed:()=>Navigator.pop(dc),child:const Text('إلغاء')),
        FilledButton(onPressed:()async{if (!form.currentState!.validate()) { return; } goals.add({'id':newId(),'title':c.text.trim(),'status':'pending'});
          await saveGoals();if (mounted) { setState(() {}); } if (dc.mounted) { Navigator.pop(dc); }},child:const Text('إضافة'))]));
    c.dispose();
  }
  Future<void> editGoal(Map<String,dynamic> g) async {
    final c=TextEditingController(text:g['title'] as String? ?? '');
    await showDialog<void>(context:context,builder:(dc)=>AlertDialog(backgroundColor:panel,title:const Text('تعديل الهدف'),
      content:TextField(controller:c,decoration:const InputDecoration(labelText:'اسم الهدف')),
      actions:[TextButton(onPressed:()=>Navigator.pop(dc),child:const Text('إلغاء')),
        FilledButton(onPressed:()async{if (c.text.trim().isEmpty) { return; } g['title'] = c.text.trim();await saveGoals();if (mounted) { setState(() {}); } if (dc.mounted) { Navigator.pop(dc); }},child:const Text('حفظ'))]));
    c.dispose();
  }
  Future<void> setGoalStatus(Map<String,dynamic> g,String s) async {g['status']=s;await saveGoals();if (mounted) { setState(() {}); }}
  Future<void> deleteGoal(String id) async {goals.removeWhere((g)=>g['id']==id);await saveGoals();if (mounted) { setState(() {}); }}

  Future<void> pomoSettings() async {
    final f=TextEditingController(text:focusMinutes.toString()),b=TextEditingController(text:breakMinutes.toString());
    await showDialog<void>(context:context,builder:(dc)=>AlertDialog(backgroundColor:panel,title:const Text('إعدادات بومودورو'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:f,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مدة التركيز بالدقائق')),
        TextField(controller:b,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مدة الراحة بالدقائق'))]),
      actions:[TextButton(onPressed:()=>Navigator.pop(dc),child:const Text('إلغاء')),
        FilledButton(onPressed:()async{final fn=int.tryParse(f.text),bn=int.tryParse(b.text);
          if (fn == null || bn == null || fn < 1 || fn > 180 || bn < 1 || bn > 60) {
            return;
          }
          focusMinutes=fn;breakMinutes=bn;isBreak=false;pomoRunning=false;pomoEndMs=null;remainingSeconds=fn*60;pomoTimer?.cancel();
          await notices.cancel(9000);await savePomo();if (mounted) { setState(() {}); } if (dc.mounted) { Navigator.pop(dc); }},child:const Text('حفظ'))]));
    f.dispose();b.dispose();
  }
  Future<void> schedulePomoNotice() async {
    if (!pomoRunning || pomoEndMs == null) {
      return;
    }
    final end=DateTime.fromMillisecondsSinceEpoch(pomoEndMs!);if (!end.isAfter(DateTime.now())) { return; }
    await notices.zonedSchedule(9000,isBreak?'انتهت الراحة ☕':'انتهت جلسة التركيز 🎉',
      isBreak?'حان وقت العودة للتركيز.':'أحسنت! خذ استراحة قصيرة.',
      tz.TZDateTime.from(end,tz.local),
      const NotificationDetails(android:AndroidNotificationDetails('pomodoro','مؤقت بومودورو',channelDescription:'تنبيهات جلسات التركيز والراحة',importance:Importance.high,priority:Priority.high)),
      androidScheduleMode:AndroidScheduleMode.inexactAllowWhileIdle);
  }
  void startPomoTicker(){
    pomoTimer?.cancel();pomoTimer=Timer.periodic(const Duration(seconds:1),(_)async{
      if (!pomoRunning || pomoEndMs == null) { return; }
      final left=((pomoEndMs!-DateTime.now().millisecondsSinceEpoch)/1000).ceil();
      if (left <= 0) { pomoTimer?.cancel(); if (mounted) { setState(() { remainingSeconds = 0; pomoRunning = false; pomoEndMs = null; }); } await savePomo(); }
      else if (mounted) { setState(() => remainingSeconds = left); }
    });
  }
  Future<void> startPomo() async {
    if (remainingSeconds <= 0) { remainingSeconds = (isBreak ? breakMinutes : focusMinutes) * 60; }
    pomoRunning=true;pomoEndMs=DateTime.now().add(Duration(seconds:remainingSeconds)).millisecondsSinceEpoch;
    await savePomo();await schedulePomoNotice();startPomoTicker();if (mounted) { setState(() {}); }
  }
  Future<void> pausePomo() async {
    if (pomoEndMs != null) { remainingSeconds = ((pomoEndMs! - DateTime.now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 100000).toInt(); }
    pomoRunning=false;pomoEndMs=null;pomoTimer?.cancel();await notices.cancel(9000);await savePomo();if (mounted) { setState(() {}); }
  }
  Future<void> resetPomo() async {
    pomoRunning=false;pomoEndMs=null;isBreak=false;remainingSeconds=focusMinutes*60;pomoTimer?.cancel();
    await notices.cancel(9000);await savePomo();if (mounted) { setState(() {}); }
  }
  Future<void> nextPomo() async {
    await notices.cancel(9000);isBreak=!isBreak;pomoRunning=false;pomoEndMs=null;
    remainingSeconds=(isBreak?breakMinutes:focusMinutes)*60;await savePomo();if (mounted) { setState(() {}); }
  }

  DateTime weekStart(DateTime d)=>DateUtils.dateOnly(d).subtract(Duration(days:d.weekday%7));
  int oldMinutes(DateTime d){final r=Map<String,dynamic>.from(oldRecords[key(d)]??{});return ['school','dart','business','project','english'].fold(0,(n,k)=>n+((r[k] as num?)?.toInt()??0));}
  int get oldWeekMinutes=>List.generate(7,(i)=>weekStart(now).add(Duration(days:i))).fold(0,(n,d)=>n+oldMinutes(d));
  int get activeDays=>List.generate(7,(i)=>weekStart(now).add(Duration(days:i))).where((d){
    final r=Map<String,dynamic>.from(oldRecords[key(d)]??{});
    return r.values.any((v)=>v==true)||['school','dart','business','project','english','contest'].any((k)=>((r[k] as num?)?.toInt()??0)>0);
  }).length;

  @override Widget build(BuildContext context){
    if (loading) { return const Scaffold(body: Center(child: CircularProgressIndicator())); }
    return Scaffold(body:SafeArea(child:CustomScrollView(slivers:[
      SliverToBoxAdapter(child:header()),SliverToBoxAdapter(child:dateCard()),
      SliverToBoxAdapter(child:pomodoroCard()),SliverToBoxAdapter(child:planSection()),
      SliverToBoxAdapter(child:goalsSection()),SliverToBoxAdapter(child:historySection()),
      const SliverToBoxAdapter(child:SizedBox(height:28)),
    ])));
  }
  Widget header()=>Padding(padding:const EdgeInsets.fromLTRB(18,18,18,12),child:Row(children:[
    Container(width:48,height:48,decoration:BoxDecoration(gradient:const LinearGradient(colors:[blue,mint]),borderRadius:BorderRadius.circular(15)),child:const Icon(Icons.rocket_launch,color:bg)),
    const SizedBox(width:12),const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('My Progress',style:TextStyle(fontSize:21,fontWeight:FontWeight.w900)),
      Text('خطط يومك… واصنع تقدمك بنفسك',style:TextStyle(color:muted,fontSize:11)),
    ])),
  ]));
  Widget dateCard()=>Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(padding:const EdgeInsets.all(17),
    decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF193B5D),Color(0xFF173D49)]),borderRadius:BorderRadius.circular(22)),
    child:Row(children:[const Icon(Icons.calendar_month,color:mint,size:30),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(DateFormat('EEEE، d MMMM yyyy','ar').format(now),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:14)),
      const SizedBox(height:4),Text(clock,style:const TextStyle(color:Color(0xFFD0E0ED),fontSize:22,fontWeight:FontWeight.w900)),
      const Text('التاريخ والوقت حسب توقيت الجهاز',style:TextStyle(color:muted,fontSize:10)),
    ])),const Icon(Icons.access_time_filled,color:mint,size:28)])));
  Widget sectionTitle(String title,{Widget? trailing})=>Padding(padding:const EdgeInsets.fromLTRB(18,22,18,10),child:Row(children:[
    Expanded(child:Text(title,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900))),if(trailing!=null)trailing,
  ]));
  Widget pomodoroCard(){
    final total=(isBreak?breakMinutes:focusMinutes)*60;
    final progress=total==0?0.0:1-remainingSeconds/total;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      sectionTitle('🍅 مؤقت بومودورو',trailing:IconButton(onPressed:pomoSettings,icon:const Icon(Icons.tune,color:mint))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(width:double.infinity,padding:const EdgeInsets.all(20),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0xFF26364C))),
        child:Column(children:[
          Text(isBreak?'وقت الراحة ☕':'وقت التركيز 🎯',style:const TextStyle(color:mint,fontWeight:FontWeight.bold)),
          const SizedBox(height:15),SizedBox(width:174,height:174,child:Stack(alignment:Alignment.center,children:[
            SizedBox.expand(child:CircularProgressIndicator(value:progress.clamp(0.0,1.0),strokeWidth:9,backgroundColor:panel2,color:mint)),
            Text(duration(remainingSeconds),style:const TextStyle(fontSize:39,fontWeight:FontWeight.w900)),
          ])),
          const SizedBox(height:14),Text('تركيز $focusMinutes دقيقة • راحة $breakMinutes دقائق',style:const TextStyle(color:muted,fontSize:12)),
          const SizedBox(height:18),Wrap(alignment:WrapAlignment.center,spacing:8,runSpacing:8,children:[
            if(pomoRunning)FilledButton.icon(onPressed:pausePomo,icon:const Icon(Icons.pause),label:const Text('إيقاف مؤقت'))
            else FilledButton.icon(onPressed:startPomo,icon:const Icon(Icons.play_arrow),label:Text(remainingSeconds==0?'ابدأ من جديد':'ابدأ')),
            OutlinedButton.icon(onPressed:resetPomo,icon:const Icon(Icons.refresh),label:const Text('إعادة')),
            if(!pomoRunning&&remainingSeconds==0)OutlinedButton.icon(onPressed:nextPomo,icon:const Icon(Icons.skip_next),label:Text(isBreak?'جلسة التركيز التالية':'ابدأ الراحة')),
          ]),
          const SizedBox(height:8),const Text('الإشعار محلي على جهازك ويعمل دون إنترنت.',style:TextStyle(color:muted,fontSize:10)),
        ]))),
    ]);
  }
  Widget planSection(){
    final items=plan;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      sectionTitle('🗓️ خطتي لليوم التالي',trailing:TextButton.icon(onPressed:chooseDate,icon:const Icon(Icons.edit_calendar,size:18),label:const Text('تغيير اليوم'))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(padding:const EdgeInsets.all(15),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0xFF26364C))),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(DateFormat('EEEE، d MMMM yyyy','ar').format(planDate),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:14))),
            Text(items.length.toString()+' أنشطة',style:const TextStyle(color:mint,fontSize:11))]),
          const SizedBox(height:4),const Text('خطط للغد في نهاية يومك. لكل يوم خطته المستقلة.',style:TextStyle(color:muted,fontSize:11)),
          const SizedBox(height:12),
          if(items.isEmpty)Container(width:double.infinity,padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:panel2,borderRadius:BorderRadius.circular(14)),
            child:const Column(children:[Icon(Icons.event_note,color:muted,size:30),SizedBox(height:8),Text('لسه مفيش أنشطة في الخطة',style:TextStyle(color:muted)),Text('أضف أول نشاط وحدد وقته ومدته',style:TextStyle(color:muted,fontSize:10))]))
          else ReorderableListView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:items.length,
            onReorderItem:(oldIndex,newIndex)async{
              final list=plan;
              final item=list.removeAt(oldIndex);
              list.insert(newIndex,item);
              plans[planKey]=list;await savePlans();if (mounted) { setState(() {}); }await schedulePlan();
            },
            itemBuilder:(context,i){
              final item=items[i],mins=(item['duration'] as num).toInt(),start=item['start'] as String;
              final p=start.split(':').map(int.parse).toList();final end=DateTime(2020,1,1,p[0],p[1]).add(Duration(minutes:mins));
              final endText=end.hour.toString().padLeft(2,'0')+':'+end.minute.toString().padLeft(2,'0');
              final priority=item['priority'] as String? ?? 'متوسطة';
              return Container(key:ValueKey(item['id']),margin:const EdgeInsets.only(bottom:8),padding:const EdgeInsets.all(11),
                decoration:BoxDecoration(color:panel2,borderRadius:BorderRadius.circular(14)),
                child:Row(children:[
                  const Icon(Icons.drag_indicator,color:muted),const SizedBox(width:5),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(item['title'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
                    const SizedBox(height:4),Text('$start – $endText • $mins دقيقة',style:const TextStyle(color:muted,fontSize:11)),
                    Text('الأولوية: $priority',style:TextStyle(color:priority=='عالية'?Colors.orangeAccent:muted,fontSize:10)),
                  ])),
                  IconButton(onPressed:()=>editActivity(old:item),icon:const Icon(Icons.edit_outlined,size:19),color:blue),
                  IconButton(onPressed:()=>deleteActivity(item['id'] as String),icon:const Icon(Icons.delete_outline,size:19),color:Colors.redAccent),
                ]));
            }),
          const SizedBox(height:8),OutlinedButton.icon(onPressed:()=>editActivity(),icon:const Icon(Icons.add),label:const Text('إضافة نشاط'),
            style:OutlinedButton.styleFrom(foregroundColor:mint,minimumSize:const Size.fromHeight(46))),
          const SizedBox(height:6),const Text('سيظهر إشعار محلي عند موعد بداية كل نشاط بعد حفظ الخطة.',style:TextStyle(color:muted,fontSize:10)),
        ]))),
    ]);
  }
  Color goalColor(String s)=>s=='done'?mint:s=='doing'?Colors.orangeAccent:muted;
  String goalLabel(String s)=>s=='done'?'اتعمل':s=='doing'?'بنعمله':'لسه متعملش';
  Widget goalsSection(){
    final done=goals.where((g)=>g['status']=='done').length;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      sectionTitle('🎯 أهدافي',trailing:Text(done.toString()+' / '+goals.length.toString()+' مكتمل',style:const TextStyle(color:mint,fontSize:11))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(padding:const EdgeInsets.all(14),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0xFF26364C))),
        child:Column(children:[
          if(goals.isEmpty)const Padding(padding:EdgeInsets.all(18),child:Text('أضف أهدافك وتابع حالتها بنفسك.',textAlign:TextAlign.center,style:TextStyle(color:muted)))
          else ...goals.map((g){
            final s=g['status'] as String? ?? 'pending';
            return Container(margin:const EdgeInsets.only(bottom:9),padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),
              decoration:BoxDecoration(color:panel2,borderRadius:BorderRadius.circular(13),border:Border.all(color:goalColor(s).withValues(alpha:0.35))),
              child:Row(children:[
                Icon(s=='done'?Icons.check_circle:s=='doing'?Icons.autorenew:Icons.radio_button_unchecked,color:goalColor(s)),
                const SizedBox(width:8),Expanded(child:Text(g['title'] as String,style:TextStyle(fontWeight:FontWeight.w600,decoration:s=='done'?TextDecoration.lineThrough:null))),
                PopupMenuButton<String>(onSelected:(v)=>setGoalStatus(g,v),child:Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:7),
                  decoration:BoxDecoration(color:goalColor(s).withValues(alpha:0.13),borderRadius:BorderRadius.circular(10)),
                  child:Text(goalLabel(s),style:TextStyle(color:goalColor(s),fontSize:10,fontWeight:FontWeight.bold))),
                  itemBuilder:(context)=>const[
                    PopupMenuItem(value:'pending',child:Text('لسه متعملش')),
                    PopupMenuItem(value:'doing',child:Text('بنعمله')),
                    PopupMenuItem(value:'done',child:Text('اتعمل')),
                  ]),
                PopupMenuButton<String>(icon:const Icon(Icons.more_vert,size:19),onSelected:(v){
                    if (v == 'edit') {
                      editGoal(g);
                    }
                    if (v == 'delete') {
                      deleteGoal(g['id'] as String);
                    }
                  },
                  itemBuilder:(context)=>const[PopupMenuItem(value:'edit',child:Text('تعديل الهدف')),PopupMenuItem(value:'delete',child:Text('حذف الهدف'))]),
              ]));
          }),
          OutlinedButton.icon(onPressed:addGoal,icon:const Icon(Icons.add),label:const Text('إضافة هدف جديد'),
            style:OutlinedButton.styleFrom(foregroundColor:mint,minimumSize:const Size.fromHeight(44))),
        ]))),
    ]);
  }
  Widget historySection(){
    final start=weekStart(now),receivedKey=key(start);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      sectionTitle('📊 ملخص سجلك السابق'),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(padding:const EdgeInsets.all(15),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0xFF26364C))),
        child:Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('وقت التعلم المسجل سابقًا',style:TextStyle(color:muted,fontSize:10)),const SizedBox(height:6),Text('$oldWeekMinutes دقيقة',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900))])),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('أيام نشيطة',style:TextStyle(color:muted,fontSize:10)),const SizedBox(height:6),Text('$activeDays / 7',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900))])),
        ]))),
      sectionTitle('💰 تقسيم جائزة المسابقة'),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(padding:const EdgeInsets.all(15),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0xFF26364C))),
        child:Column(children:[
          const Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text('الجائزة الأسبوعية',style:TextStyle(fontWeight:FontWeight.bold)),Text('100 ريال',style:TextStyle(color:mint,fontWeight:FontWeight.w900,fontSize:20))]),
          const Divider(color:Color(0xFF26364C),height:22),
          moneyRow('📚 التعليم وتطوير المهارات','60 ريال'),moneyRow('🏦 الادخار','20 ريال'),moneyRow('🎮 الترفيه','15 ريال'),moneyRow('🛟 الاحتياطي','5 ريال'),
          CheckboxListTile(value:incomeReceived[receivedKey]??false,onChanged:(v)async{
            incomeReceived[receivedKey]=v??false;final p=await SharedPreferences.getInstance();await p.setString('weekly_income_received_v1',jsonEncode(incomeReceived));if (mounted) { setState(() {}); }
          },activeColor:mint,contentPadding:EdgeInsets.zero,dense:true,title:const Text('استلمت جائزة هذا الأسبوع',style:TextStyle(fontSize:12)),controlAffinity:ListTileControlAffinity.leading),
        ]))),
    ]);
  }
  Widget moneyRow(String label,String amount)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(children:[
    Expanded(child:Text(label,style:const TextStyle(fontSize:12))),Text(amount,style:const TextStyle(fontWeight:FontWeight.bold)),
  ]));
}
