// Flutter 3.50 deprecates the Material re-export while its replacement package is not part of this app's SDK dependencies.
// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const bg=Color(0xFF0B1220), panel=Color(0xFF121D2E), panel2=Color(0xFF1A2940), blue=Color(0xFF60A5FA), mint=Color(0xFF43D9C5), muted=Color(0xFF9AABC0);
final notices=FlutterLocalNotificationsPlugin();
const tasks=[('contest','مهمة المسابقة اليومية','🏆','أولوية يومية'),('school','المدرسة والمذاكرة','📚','90 دقيقة'),('dart','Dart والبرمجة','💻','60 دقيقة'),('business','البيزنس والإدارة','📈','حسب الخطة الأسبوعية'),('project','المشروع العملي','🚀','2–4 ساعات أسبوعيًا'),('english','اللغة الإنجليزية','🇬🇧','20 دقيقة'),('play','اللعب والترفيه','🎮','ساعة'),('rest','الراحة','☕','وقت مفتوح')];

const remoteChannel = AndroidNotificationChannel(
  'my_progress_remote',
  'إشعارات My Progress',
  description: 'التذكيرات والإشعارات المرسلة إلى تطبيق My Progress',
  importance: Importance.high,
);

Future<void> initializeFirebaseTopic() async {
  try {
    await Firebase.initializeApp();

    final androidNotifications =
        notices.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidNotifications?.createNotificationChannel(remoteChannel);

    final messaging = FirebaseMessaging.instance;
    final permission = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (permission.authorizationStatus == AuthorizationStatus.authorized ||
        permission.authorizationStatus == AuthorizationStatus.provisional) {
      await messaging.subscribeToTopic('my_progress_device');
    }

    // Firebase normally carries topic subscriptions across token rotation.
    // Re-subscribing here makes recovery explicit after a token refresh.
    messaging.onTokenRefresh.listen((_) async {
      try {
        await messaging.subscribeToTopic('my_progress_device');
      } catch (error) {
        debugPrint('FCM topic resubscribe failed: $error');
      }
    });

    // FCM notification payloads are displayed by Android while the app is
    // backgrounded. Show them locally while the app is in the foreground.
    FirebaseMessaging.onMessage.listen((message) async {
      final notification = message.notification;
      if (notification == null) return;
      await notices.show(
        message.hashCode,
        notification.title ?? 'My Progress',
        notification.body ?? '',
        NotificationDetails(
          android: AndroidNotificationDetails(
            remoteChannel.id,
            remoteChannel.name,
            channelDescription: remoteChannel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    });

    debugPrint('Firebase topic subscription initialized.');
  } catch (error) {
    // Keep the offline tracker usable even if Firebase config or internet
    // is temporarily unavailable. Topic subscription is retried next launch.
    debugPrint('Firebase notifications unavailable: $error');
  }
}

Future<void> main() async {
 WidgetsFlutterBinding.ensureInitialized(); await initializeDateFormatting('ar'); Intl.defaultLocale='ar'; tzdata.initializeTimeZones();
 tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
 await notices.initialize(const InitializationSettings(android:AndroidInitializationSettings('@mipmap/ic_launcher')));
 await notices.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
 await initializeFirebaseTopic();
 runApp(const App());
}
class App extends StatelessWidget { const App({super.key}); @override Widget build(BuildContext c)=>MaterialApp(debugShowCheckedModeBanner:false,title:'My Progress',theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:bg,colorScheme:const ColorScheme.dark(primary:blue,secondary:mint),useMaterial3:true),locale:const Locale('ar'), supportedLocales:const [Locale('ar')], localizationsDelegates:GlobalMaterialLocalizations.delegates, home:const Home()); }
class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState()=>_HomeState(); }
class _HomeState extends State<Home>{
 DateTime day=DateTime.now(); Map<String,dynamic> data={}; Map<String,bool> incomeReceived={}; List<String> times=[]; final values=<String,TextEditingController>{}; final checks=<String,bool>{}; bool busy=true;
 String key(DateTime d)=>DateFormat('yyyy-MM-dd').format(d);
 Map<String,dynamic> get record=>Map<String,dynamic>.from(data[key(day)]??{});
 int mins(Map<String,dynamic> d,String id)=>(d[id] as num?)?.toInt()??0;
 bool done(Map<String,dynamic> d,String id)=>d['done_'+id] as bool? ?? mins(d,id)>0;
 int get count=>tasks.where((a)=>done(record,a.$1)).length; int get pct=>(count*100/tasks.length).round();
 int get learning=>['school','dart','business','project','english'].fold(0,(n,id)=>n+mins(record,id));
 @override void initState(){super.initState();for(final a in tasks){values[a.$1]=TextEditingController();checks[a.$1]=false;}load();}
 @override void dispose(){for(final c in values.values){c.dispose();}super.dispose();}
 Future<void> load() async {final p=await SharedPreferences.getInstance();final raw=p.getString('my_progress_data_v1');if(raw!=null){data=Map<String,dynamic>.from(jsonDecode(raw));}final incomeRaw=p.getString('weekly_income_received_v1');if(incomeRaw!=null){incomeReceived=Map<String,bool>.from(jsonDecode(incomeRaw));}times=p.getStringList('reminder_times_v1')??[];sync();if(mounted){setState(()=>busy=false);}await schedule();}
 void sync(){final d=record;for(final a in tasks){final n=mins(d,a.$1);values[a.$1]!.text=n==0?'':n.toString();checks[a.$1]=done(d,a.$1);}}
 Future<void> save() async {final d=<String,dynamic>{};for(final a in tasks){d[a.$1]=(int.tryParse(values[a.$1]!.text)??0).clamp(0,1440);d['done_'+a.$1]=checks[a.$1]??false;}data[key(day)]=d;final p=await SharedPreferences.getInstance();await p.setString('my_progress_data_v1',jsonEncode(data));setState((){});if(mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('اتحفظ تقدمك بنجاح 💾')));}}
 DateTime start(DateTime d)=>DateTime(d.year,d.month,d.day).subtract(Duration(days:(d.weekday%7+1)%7));
 String weekKey(DateTime d)=>key(start(d));
 Future<void> setIncomeReceived(bool value) async {incomeReceived[weekKey(day)]=value;final p=await SharedPreferences.getInstance();await p.setString('weekly_income_received_v1',jsonEncode(incomeReceived));if(mounted){setState((){});}}
 List<DateTime> week()=>List.generate(7,(i)=>start(day).add(Duration(days:i)));
 int total(DateTime d){final v=Map<String,dynamic>.from(data[key(d)]??{});return ['school','dart','business','project','english'].fold(0,(n,id)=>n+mins(v,id));}
 int active()=>week().where((d){final v=Map<String,dynamic>.from(data[key(d)]??{});return tasks.any((a)=>done(v,a.$1));}).length;
 String fmt(int n)=>n>=60?(n/60).toStringAsFixed(n%60==0?0:1)+' س':n.toString()+' د';
 Future<void> addTime() async {final t=await showTimePicker(context:context,initialTime:const TimeOfDay(hour:18,minute:0));if(t==null){return;}final s=t.hour.toString().padLeft(2,'0')+':'+t.minute.toString().padLeft(2,'0');if(times.contains(s)){return;}setState(()=>times=[...times,s]..sort());final p=await SharedPreferences.getInstance();await p.setStringList('reminder_times_v1',times);await schedule();}
 Future<void> removeTime(String s) async {setState(()=>times.remove(s));final p=await SharedPreferences.getInstance();await p.setStringList('reminder_times_v1',times);await schedule();}
 Future<void> schedule() async {await notices.cancelAll();for(int i=0;i<times.length;i++){final v=times[i].split(':').map(int.parse).toList();final now=tz.TZDateTime.now(tz.local);var next=tz.TZDateTime(tz.local,now.year,now.month,now.day,v[0],v[1]);if(!next.isAfter(now)){next=next.add(const Duration(days:1));}await notices.zonedSchedule(100+i,'My Progress 🚀','راجع أنشطتك وخد خطوة صغيرة ناحية هدفك 💪',next,const NotificationDetails(android:AndroidNotificationDetails('daily','التذكيرات اليومية',channelDescription:'تذكيرات My Progress',importance:Importance.high,priority:Priority.high)),androidScheduleMode:AndroidScheduleMode.inexactAllowWhileIdle,matchDateTimeComponents:DateTimeComponents.time);}
 var f=tz.TZDateTime.now(tz.local);while(f.weekday!=DateTime.friday){f=f.add(const Duration(days:1));}f=tz.TZDateTime(tz.local,f.year,f.month,f.day,19);if(!f.isAfter(tz.TZDateTime.now(tz.local))){f=f.add(const Duration(days:7));}await notices.zonedSchedule(900,'تقريرك الأسبوعي 📊','راجع أسبوعك واحتفل بكل خطوة أنجزتها!',f,const NotificationDetails(android:AndroidNotificationDetails('weekly','التقرير الأسبوعي',importance:Importance.defaultImportance)),androidScheduleMode:AndroidScheduleMode.inexactAllowWhileIdle,matchDateTimeComponents:DateTimeComponents.dayOfWeekAndTime);}
 @override Widget build(BuildContext c){if(busy){return const Scaffold(body:Center(child:CircularProgressIndicator()));}return Scaffold(body:SafeArea(child:CustomScrollView(slivers:[
 SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,18,18,12),child:Row(children:[Container(width:48,height:48,decoration:BoxDecoration(gradient:const LinearGradient(colors:[blue,mint]),borderRadius:BorderRadius.circular(15)),child:const Icon(Icons.rocket_launch,color:bg)),const SizedBox(width:12),const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('My Progress',style:TextStyle(fontSize:21,fontWeight:FontWeight.w900)),Text('خطوة صغيرة كل يوم… فرق كبير مع الوقت',style:TextStyle(color:muted,fontSize:11))])),IconButton(onPressed:(){setState(()=>day=DateTime.now());sync();},icon:const Icon(Icons.today,color:blue))]))),
 SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF193B5D),Color(0xFF173D49)]),borderRadius:BorderRadius.circular(25),border:Border.all(color:const Color(0xFF31516B))),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('YOUR DAILY JOURNEY ✨',style:TextStyle(color:Color(0xFF9ED7FF),fontSize:10)),const SizedBox(height:8),Text(DateUtils.isSameDay(day,DateTime.now())?'أهلاً بيك! 👋':'يوم جديد للتقدم ✍️',style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),const SizedBox(height:6),Text(pct==100?'ممتاز! خلصت كل أنشطة اليوم 👏':'ابدأ بأول مهمة، وكل خطوة بتفرق 🌱',style:const TextStyle(color:Color(0xFFD0E0ED),fontSize:12))])),const SizedBox(width:14),SizedBox(width:88,height:88,child:Stack(alignment:Alignment.center,children:[CircularProgressIndicator(value:pct/100,strokeWidth:8,backgroundColor:Colors.white12,color:mint),Text(pct.toString()+'%',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:21))]))])))),
 SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:stat('⏱️ وقت التعلم',fmt(learning))),const SizedBox(width:8),Expanded(child:stat('🔥 أيام نشيطة',active().toString()+'/7')),const SizedBox(width:8),Expanded(child:stat('🏆 الإنجاز',pct.toString()+'%'))]))),
 SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,4,18,8),child:Row(children:[const Expanded(child:Text('📋 أنشطة اليوم',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold))),TextButton(onPressed:()async{final d=await showDatePicker(context:context,initialDate:day,firstDate:DateTime(2024),lastDate:DateTime(2035));if(d!=null){setState((){day=d;sync();});}},child:Text(DateFormat('d MMMM','ar').format(day)))]))),
 SliverList(delegate:SliverChildBuilderDelegate((c,i)=>activity(tasks[i]),childCount:tasks.length)),
 SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(16),child:FilledButton.icon(onPressed:save,icon:const Icon(Icons.save),label:const Text('حفظ تقدم اليوم'),style:FilledButton.styleFrom(backgroundColor:mint,foregroundColor:bg,minimumSize:const Size.fromHeight(50))))),
 SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(16,4,16,30),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('📆 ملخص الأسبوع',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:10),weekCard(),const SizedBox(height:18),const Text('💰 دخل المسابقة وإدارة الجائزة',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:8),moneyCard(),const SizedBox(height:18),const Text('🔔 مواعيد التذكير',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:6),const Text('إشعارات محلية على جهازك، لا تحتاج إلى إنترنت.',style:TextStyle(color:muted,fontSize:12)),const SizedBox(height:8),reminderCard(),const SizedBox(height:16),Container(width:double.infinity,padding:const EdgeInsets.all(16),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF263452),Color(0xFF292C4A)]),borderRadius:BorderRadius.circular(18)),child:const Text('💬 رسالة اليوم\nكل إنجاز كبير بدأ بخطوة صغيرة. استمر! 🌱',style:TextStyle(height:1.8,fontWeight:FontWeight.w600)))])))
 ])));}
 Widget stat(String title,String value)=>Container(padding:const EdgeInsets.all(11),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFF26364C))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:muted,fontSize:10),maxLines:1),const SizedBox(height:7),FittedBox(child:Text(value,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:19)))]));
 Widget activity((String,String,String,String) a)=>Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:5),child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(17),border:Border.all(color:const Color(0xFF26364C))),child:Row(children:[Container(width:42,height:42,alignment:Alignment.center,decoration:BoxDecoration(color:panel2,borderRadius:BorderRadius.circular(13)),child:Text(a.$3,style:const TextStyle(fontSize:20))),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a.$2,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:13)),Text('الهدف: '+a.$4,style:const TextStyle(color:muted,fontSize:10)),Row(children:[SizedBox(width:20,height:20,child:Checkbox(value:checks[a.$1],onChanged:(v)=>setState(()=>checks[a.$1]=v??false),activeColor:mint,visualDensity:VisualDensity.compact)),const Text('تم إنجاز النشاط',style:TextStyle(color:muted,fontSize:10))])])),SizedBox(width:74,child:TextField(controller:values[a.$1],keyboardType:TextInputType.number,textAlign:TextAlign.center,decoration:InputDecoration(hintText:'0',suffixText:'د',filled:true,fillColor:panel2,contentPadding:const EdgeInsets.symmetric(vertical:10),border:OutlineInputBorder(borderRadius:BorderRadius.circular(10),borderSide:BorderSide.none))))])));
 Widget moneyCard()=>Container(padding:const EdgeInsets.all(15),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(17),border:Border.all(color:const Color(0xFF26364C))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('راتب المسابقة الأسبوعي',style:TextStyle(fontWeight:FontWeight.bold)),Text('100 ريال',style:TextStyle(color:mint,fontSize:20,fontWeight:FontWeight.w900))]),const SizedBox(height:5),const Text('الجائزة دخل أسبوعي مخصص لبناء مستقبلك؛ مصاريفك الأساسية يتكفّل بها والدك.',style:TextStyle(color:muted,fontSize:11,height:1.6)),const Divider(color:Color(0xFF26364C),height:22),...[( 'التعليم وتطوير المهارات',60,'📚'),('الادخار',20,'🏦'),('الترفيه',15,'🎮'),('الاحتياطي',5,'🛟')].map((x)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[Text(x.$3),const SizedBox(width:8),Expanded(child:Text(x.$1,style:const TextStyle(fontSize:12))),Text('${x.$2} ريال',style:const TextStyle(fontWeight:FontWeight.bold))]))),const Divider(color:Color(0xFF26364C),height:18),CheckboxListTile(value:incomeReceived[weekKey(day)]??false,onChanged:(v)=>setIncomeReceived(v??false),activeColor:mint,contentPadding:EdgeInsets.zero,dense:true,title:const Text('استلمت جائزة المسابقة لهذا الأسبوع',style:TextStyle(fontSize:12,fontWeight:FontWeight.bold)),subtitle:const Text('ضع علامة بعد استلام الـ100 ريال',style:TextStyle(color:muted,fontSize:10)),controlAffinity:ListTileControlAffinity.leading)]));
 Widget weekCard()=>Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(17),border:Border.all(color:const Color(0xFF26364C))),child:Column(children:[Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('من السبت إلى الجمعة',style:TextStyle(color:muted,fontSize:11)),Text(fmt(week().fold(0,(s,d)=>s+total(d))),style:const TextStyle(color:mint,fontWeight:FontWeight.bold))]),const SizedBox(height:12),Row(children:week().map((d){final v=Map<String,dynamic>.from(data[key(d)]??{});final p=(tasks.where((a)=>done(v,a.$1)).length*100/tasks.length).round();return Expanded(child:Column(children:[Text(['ح','ن','ث','ر','خ','ج','س'][d.weekday%7],style:const TextStyle(color:muted,fontSize:10)),const SizedBox(height:6),CircleAvatar(radius:15,backgroundColor:panel2,child:Text(d.day.toString(),style:const TextStyle(fontSize:10))),Text(p.toString()+'%',style:const TextStyle(color:mint,fontSize:9))]));}).toList()),const Divider(color:Color(0xFF26364C)),Text('الأيام النشطة: '+active().toString()+' من 7',style:const TextStyle(fontSize:11))]));
 Widget reminderCard()=>Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(17),border:Border.all(color:const Color(0xFF26364C))),child:Column(children:[if(times.isEmpty)const Text('لم تضف مواعيد بعد.',style:TextStyle(color:muted,fontSize:12)),...times.map((s)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,leading:const Icon(Icons.notifications_active_outlined,color:mint),title:Text(s),trailing:IconButton(onPressed:()=>removeTime(s),icon:const Icon(Icons.delete_outline,color:Colors.redAccent)))),OutlinedButton.icon(onPressed:addTime,icon:const Icon(Icons.add_alarm),label:const Text('إضافة موعد تذكير'),style:OutlinedButton.styleFrom(foregroundColor:mint,minimumSize:const Size.fromHeight(43))),const SizedBox(height:5),const Text('تتكرر المواعيد يوميًا. تذكير التقرير الأسبوعي يوم الجمعة الساعة 7 مساءً.',style:TextStyle(color:muted,fontSize:10))]));
}
