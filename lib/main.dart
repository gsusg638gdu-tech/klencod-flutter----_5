import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const weekDays = ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'];
const hMonths = ['محرم','صفر','ربيع الأول','ربيع الآخر','جمادى الأولى','جمادى الآخرة',
  'رجب','شعبان','رمضان','شوال','ذو القعدة','ذو الحجة'];
const gMonths = ['يناير','فبراير','مارس','أبريل','مايو','يونيو',
  'يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
const methods = {'uq': 'أم القرى', 'civil': 'الحساب المدني', 'astro': 'الحساب الفلكي الجدولي'};
const monthColors = [
  Color(0xFF1F4E5F), Color(0xFF5D4E75), Color(0xFF2E6B4F), Color(0xFF386A72),
  Color(0xFF7A5230), Color(0xFF6B4A5E), Color(0xFF34568B), Color(0xFF4B5D8A),
  Color(0xFF2D1E6B), Color(0xFF8A5A14), Color(0xFF4F5B2A), Color(0xFF0F5C45),
];
// الاسم، المنطقة الزمنية، خط العرض، خط الطول
const countries = [
  ('ليبيا','Africa/Tripoli',32.89,13.19), ('مصر','Africa/Cairo',30.04,31.24),
  ('تونس','Africa/Tunis',36.81,10.18), ('الجزائر','Africa/Algiers',36.75,3.06),
  ('المغرب','Africa/Casablanca',34.02,-6.84), ('موريتانيا','Africa/Nouakchott',18.09,-15.98),
  ('السودان','Africa/Khartoum',15.50,32.56), ('الصومال','Africa/Mogadishu',2.05,45.32),
  ('جيبوتي','Africa/Djibouti',11.59,43.15), ('جزر القمر','Indian/Comoro',-11.70,43.26),
  ('السعودية','Asia/Riyadh',24.71,46.68), ('اليمن','Asia/Aden',15.37,44.19),
  ('عُمان','Asia/Muscat',23.59,58.41), ('الإمارات','Asia/Dubai',24.45,54.38),
  ('قطر','Asia/Qatar',25.29,51.53), ('البحرين','Asia/Bahrain',26.23,50.59),
  ('الكويت','Asia/Kuwait',29.38,47.99), ('العراق','Asia/Baghdad',33.31,44.37),
  ('سوريا','Asia/Damascus',33.51,36.28), ('الأردن','Asia/Amman',31.95,35.93),
  ('لبنان','Asia/Beirut',33.89,35.50), ('فلسطين','Asia/Hebron',31.78,35.23),
];

class Settings extends ChangeNotifier {
  late SharedPreferences p;
  String get method => p.getString('method') ?? 'uq';
  int get countryIndex => p.getInt('country') ?? 0;
  get country => countries[countryIndex];
  // التصحيح يُحفظ لكل دولة على حدة
  int get offset => p.getInt('offset$countryIndex') ?? 0;
  int get tasbih => p.getInt('tasbih') ?? 0;
  ThemeMode get theme => ThemeMode.values[p.getInt('theme') ?? 0];

  Future<void> save(String key, Object value) async {
    final f = value is int ? p.setInt(key, value) : p.setString(key, '$value');
    notifyListeners();
    await f;
  }
}

final settings = Settings();

class HDate {
  final int y, m, d;
  const HDate(this.y, this.m, this.d);
  int get key => y * 10000 + m * 100 + d;
  String get text => '$d ${hMonths[m - 1]} $y هـ';
}

tz.TZDateTime nowThere() => tz.TZDateTime.now(tz.getLocation(settings.country.$2));
DateTime today() {
  final n = nowThere();
  return DateTime.utc(n.year, n.month, n.day);
}
DateTime addDays(DateTime g, int n) => g.add(Duration(days: n));
String gText(DateTime g) => '${g.day} ${gMonths[g.month - 1]} ${g.year} م';
String dayName(DateTime g) => weekDays[g.weekday - 1];

int get _epoch => settings.method == 'astro' ? 1948439 : 1948440;
int _tab(int y, int m, int d) =>
    d + (29.5 * (m - 1)).ceil() + (y - 1) * 354 + (3 + 11 * y) ~/ 30 + _epoch - 1;

HDate hijriOf(DateTime g) {
  final a = addDays(g, settings.offset);
  if (settings.method == 'uq') {
    final h = HijriCalendar.fromDate(DateTime(a.year, a.month, a.day, 12));
    return HDate(h.hYear, h.hMonth, h.hDay);
  }
  final jd = (a.millisecondsSinceEpoch / 86400000).floor() + 2440588;
  final y = (30 * (jd - _epoch) + 10646) ~/ 10631;
  final m = min(12, ((jd - (29 + _tab(y, 1, 1))) / 29.5).ceil() + 1);
  return HDate(y, m, jd - _tab(y, m, 1) + 1);
}

DateTime gregorianOf(int y, int m, int d) {
  final target = HDate(y, m, d).key;
  var g = DateTime.utc(1970).add(Duration(days: _tab(y, m, d) - 2440588 - settings.offset));
  while (hijriOf(g).key < target) {
    g = addDays(g, 1);
  }
  while (hijriOf(g).key > target) {
    g = addDays(g, -1);
  }
  return g;
}

int monthLength(int y, int m) => gregorianOf(m == 12 ? y + 1 : y, m % 12 + 1, 1)
    .difference(gregorianOf(y, m, 1)).inDays;
bool isWhite(int m, int d) => d >= 13 && d <= 15 && !(m == 12 && d == 13);

/// الشروق والغروب بالساعات (تقريبي)
(double, double) sunTimes() {
  final n = nowThere(), c = settings.country;
  final day = today().difference(DateTime.utc(n.year)).inDays + 1;
  const rad = pi / 180;
  final decl = -23.44 * rad * cos(2 * pi * (day + 10) / 365);
  final lat = c.$3 * rad, b = 2 * pi * (day - 81) / 364;
  final eot = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b);
  final half = acos((sin(-0.833 * rad) - sin(lat) * sin(decl)) /
      (cos(lat) * cos(decl))) / rad / 15;
  final noon = 12 - c.$4 / 15 - eot / 60 + n.timeZoneOffset.inMinutes / 60;
  return (noon - half, noon + half);
}

String clock(double h) {
  final t = (h * 60).round();
  return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
}

List<(String, DateTime)> upcoming() {
  final t = today(), h = hijriOf(t);
  const occasions = [('رأس السنة الهجرية',1,1), ('عاشوراء',1,10), ('المولد النبوي',3,12),
    ('أول رمضان',9,1), ('عيد الفطر',10,1), ('يوم عرفة',12,9), ('عيد الأضحى',12,10)];
  final list = <(String, DateTime)>[];
  for (final o in occasions) {
    var g = gregorianOf(h.y, o.$2, o.$3);
    if (g.isBefore(t)) g = gregorianOf(h.y + 1, o.$2, o.$3);
    list.add((o.$1, g));
  }
  for (var i = 0; i < 60; i++) {
    final g = addDays(t, i), x = hijriOf(g);
    if (isWhite(x.m, x.d)) {
      list.add(('الأيام البيض', g));
      break;
    }
  }
  return list..sort((a, b) => a.$2.compareTo(b.$2));
}

String remaining(DateTime g) {
  final n = g.difference(today()).inDays;
  if (n < 0) return 'قبل ${-n} يوماً';
  return n == 0 ? 'اليوم' : n == 1 ? 'غداً' : 'بعد $n يوماً';
}

void showDay(BuildContext c, DateTime g) => showModalBottomSheet(
      context: c,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(dayName(g), style: Theme.of(c).textTheme.headlineMedium),
            Text(hijriOf(g).text, style: Theme.of(c).textTheme.titleLarge),
            Text(gText(g)),
            Text(remaining(g)),
          ]),
        ),
      ),
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  settings.p = await SharedPreferences.getInstance();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  ThemeData theme(Brightness b) => ThemeData(
      colorScheme: ColorScheme.fromSeed(
          seedColor: monthColors[hijriOf(today()).m - 1], brightness: b));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (_, __) => MaterialApp(
          title: 'تاريخ الهجري',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: theme(Brightness.light),
          darkTheme: theme(Brightness.dark),
          themeMode: settings.theme,
          home: const Shell(),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (_, __) => Scaffold(
          appBar: AppBar(title: Text('تاريخ الهجري، ${settings.country.$1}'), centerTitle: true),
          body: [HomePage(), const CalendarPage(), EventsPage(), MorePage(), SettingsPage()][tab],
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), label: 'الرئيسية'),
              NavigationDestination(icon: Icon(Icons.calendar_month), label: 'التقويم'),
              NavigationDestination(icon: Icon(Icons.celebration_outlined), label: 'المناسبات'),
              NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'المزيد'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'الإعدادات'),
            ],
          ),
        ),
      );
}

// ===== السماء الحية =====
class SkyPainter extends CustomPainter {
  final double now, rise, set;
  final int day;
  SkyPainter(this.now, this.rise, this.set, this.day);

  @override
  void paint(Canvas c, Size s) {
    final dawn = now > rise - 1 && now < rise + .7;
    final dusk = now > set - 1 && now < set + .6;
    final night = !dawn && !dusk && (now < rise || now > set);
    final colors = dawn
        ? const [Color(0xFF3B3F78), Color(0xFFF2A07B)]
        : dusk
            ? const [Color(0xFF4A2A6A), Color(0xFFF2703F)]
            : night
                ? const [Color(0xFF060B26), Color(0xFF1D2B5C)]
                : const [Color(0xFF1565C0), Color(0xFF64B5F6)];
    final rect = Offset.zero & s;
    c.drawRect(rect, Paint()..shader = LinearGradient(colors: colors,
        begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(rect));
    final light = Paint()..color = const Color(0xFFFFE6A7);
    if (night) {
      final r = Random(7);
      for (var i = 0; i < 60; i++) {
        c.drawCircle(Offset(r.nextDouble() * s.width, r.nextDouble() * s.height * .7),
            r.nextDouble() * 1.5, Paint()..color = Colors.white70);
      }
      const radius = 24.0;
      final phase = (day - 1) / 29.5, k = cos(2 * pi * phase);
      final side = phase < .5 ? 1.0 : -1.0;
      final pts = [
        for (var i = 0; i <= 40; i++)
          Offset(side * radius * cos(-pi / 2 + pi * i / 40), radius * sin(-pi / 2 + pi * i / 40)),
        for (var i = 0; i <= 40; i++)
          Offset(side * k * radius * cos(pi / 2 - pi * i / 40), radius * sin(pi / 2 - pi * i / 40)),
      ];
      c.drawPath(Path()..addPolygon([for (final p in pts) p + Offset(s.width * .2, 45)], true), light);
    } else {
      final t = ((now - rise) / (set - rise)).clamp(0.0, 1.0);
      final sun = Offset(s.width * (.9 - .8 * t), s.height * (.82 - .65 * sin(pi * t)));
      c.drawCircle(sun, 34, Paint()..color = Colors.amber.withOpacity(.3));
      c.drawCircle(sun, 20, light);
    }
    c.drawPath(
        Path()
          ..moveTo(0, s.height)
          ..lineTo(0, s.height * .85)
          ..quadraticBezierTo(s.width * .25, s.height * .68, s.width * .55, s.height * .88)
          ..quadraticBezierTo(s.width * .8, s.height, s.width, s.height * .8)
          ..lineTo(s.width, s.height),
        Paint()..color = const Color(0xCC1A1020));
  }

  @override
  bool shouldRepaint(SkyPainter o) => true;
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Widget strip(BuildContext c, String title, int dir) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Text(title, style: Theme.of(c).textTheme.titleMedium)),
        SizedBox(
          height: 130,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: 90,
            itemBuilder: (c, i) {
              final g = addDays(today(), dir * (i + 1)), h = hijriOf(g);
              return SizedBox(
                width: 100,
                child: Card(
                  child: InkWell(
                    onTap: () => showDay(c, g),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(children: [
                          Text(dayName(g)),
                          Text('${h.d}', style: Theme.of(c).textTheme.headlineSmall),
                          Text(hMonths[h.m - 1]),
                          Text('${g.day} ${gMonths[g.month - 1]}'),
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final g = today(), h = hijriOf(g), len = monthLength(h.y, h.m);
    final n = nowThere(), now = n.hour + n.minute / 60;
    final (rise, set) = sunTimes();
    final next = upcoming().first;
    final left = ((set - now) * 60).round();
    const white = TextStyle(color: Colors.white,
        shadows: [Shadow(blurRadius: 6, color: Colors.black54)]);
    Widget tile(IconData i, String a, String b) =>
        Card(child: ListTile(leading: Icon(i), title: Text(a), subtitle: Text(b)));
    return ListView(padding: const EdgeInsets.all(8), children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: CustomPaint(
          painter: SkyPainter(now, rise, set, h.d),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 70),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dayName(g), style: white.copyWith(fontSize: 24)),
              Text('${h.d} ${hMonths[h.m - 1]}',
                  style: white.copyWith(fontSize: 34, fontWeight: FontWeight.bold)),
              Text('${h.y} هـ', style: white.copyWith(fontSize: 18)),
              Text(gText(g), style: white),
              if (now >= set) Text('دخلت ليلة ${hijriOf(addDays(g, 1)).text}', style: white),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 8),
      LinearProgressIndicator(value: h.d / len, minHeight: 7),
      Text('اليوم ${h.d} من $len', textAlign: TextAlign.center),
      tile(Icons.wb_twilight, 'الشروق ${clock(rise)}، الغروب ${clock(set)}',
          left > 0
              ? '${h.m == 9 ? 'باقي على الإفطار' : 'باقي على الغروب'} ${left ~/ 60} س و${left % 60} د (تقريبي)'
              : 'غربت الشمس'),
      tile(Icons.celebration, next.$1, remaining(next.$2)),
      if (g.weekday == DateTime.friday)
        tile(Icons.menu_book, 'جمعة مباركة', 'لا تنسَ سورة الكهف'),
      strip(context, 'الأيام القادمة', 1),
      strip(context, 'الأيام الماضية', -1),
    ]);
  }
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarState();
}

class _CalendarState extends State<CalendarPage> {
  late int y = hijriOf(today()).y, m = hijriOf(today()).m;

  void move(int step) {
    final i = y * 12 + m - 1 + step;
    if (i ~/ 12 < 1357 || i ~/ 12 > 1498) return;
    setState(() {
      y = i ~/ 12;
      m = i % 12 + 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final first = gregorianOf(y, m, 1), len = monthLength(y, m);
    final last = addDays(first, len - 1), lead = (first.weekday + 1) % 7;
    final scheme = Theme.of(context).colorScheme;
    Widget nav(IconData i, int s) => IconButton(icon: Icon(i), onPressed: () => move(s));
    return ListView(padding: const EdgeInsets.all(8), children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        nav(Icons.keyboard_double_arrow_right, -12),
        nav(Icons.chevron_right, -1),
        Text('${hMonths[m - 1]} $y', style: Theme.of(context).textTheme.titleLarge),
        nav(Icons.chevron_left, 1),
        nav(Icons.keyboard_double_arrow_left, 12),
      ]),
      Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
        for (var i = 0; i < 12; i++)
          ChoiceChip(label: Text(hMonths[i]), selected: m == i + 1,
              onSelected: (_) => setState(() => m = i + 1)),
      ]),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: .8,
        children: [
          for (final d in ['سبت','أحد','اثنين','ثلاثاء','أربعاء','خميس','جمعة'])
            Center(child: FittedBox(child: Text(d))),
          for (var i = 0; i < lead; i++) const SizedBox(),
          for (var d = 1; d <= len; d++)
            InkWell(
              onTap: () => showDay(context, addDays(first, d - 1)),
              child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: addDays(first, d - 1) == today()
                      ? scheme.primaryContainer
                      : isWhite(m, d) ? scheme.tertiaryContainer : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$d', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('${addDays(first, d - 1).day}/${addDays(first, d - 1).month}',
                      style: const TextStyle(fontSize: 10)),
                ]),
              ),
            ),
        ],
      ),
      ListTile(title: const Text('أول الشهر'), subtitle: Text('${dayName(first)} ${gText(first)}')),
      ListTile(title: const Text('آخر الشهر'), subtitle: Text('${dayName(last)} ${gText(last)}')),
    ]);
  }
}

class EventsPage extends StatelessWidget {
  const EventsPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(children: [
        for (final e in upcoming())
          Card(
            child: ListTile(
              title: Text(e.$1),
              subtitle: Text('${dayName(e.$2)} ${hijriOf(e.$2).text}\n${gText(e.$2)}'),
              trailing: Text(remaining(e.$2)),
              onTap: () => showDay(context, e.$2),
            ),
          ),
        const Padding(padding: EdgeInsets.all(16),
            child: Text('المواعيد حسابية، وقد تختلف حسب رؤية الهلال في بلدك.')),
      ]);
}

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  Future<void> convert(BuildContext context) async {
    final d = await showDatePicker(context: context, initialDate: DateTime(2000),
        firstDate: DateTime(1940), lastDate: DateTime(2076));
    if (d == null || !context.mounted) return;
    final g = DateTime.utc(d.year, d.month, d.day);
    final b = hijriOf(g), t = hijriOf(today());
    var age = t.y - b.y;
    if (t.m * 100 + t.d < b.m * 100 + b.d) age--;
    showDialog(context: context, builder: (_) => AlertDialog(
        title: Text(b.text),
        content: Text('${dayName(g)} ${gText(g)}'
            '${g.isAfter(today()) ? '' : '\nالعمر الهجري: $age سنة'}')));
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(onPressed: () => convert(context),
            icon: const Icon(Icons.cake), label: const Text('حوّل تاريخاً واعرف عمرك الهجري')),
        const SizedBox(height: 40),
        const Center(child: Text('المسبحة')),
        Center(
          child: InkResponse(
            radius: 100,
            onTap: () {
              HapticFeedback.lightImpact();
              settings.save('tasbih', settings.tasbih + 1);
            },
            child: CircleAvatar(radius: 90,
                child: Text('${settings.tasbih}', style: const TextStyle(fontSize: 48))),
          ),
        ),
        TextButton(onPressed: () => settings.save('tasbih', 0), child: const Text('تصفير')),
      ]);
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        const Text('الدولة'),
        DropdownButton<int>(
          isExpanded: true,
          value: settings.countryIndex,
          items: [for (var i = 0; i < countries.length; i++)
            DropdownMenuItem(value: i, child: Text(countries[i].$1))],
          onChanged: (v) => settings.save('country', v!),
        ),
        const SizedBox(height: 24),
        const Text('طريقة الحساب'),
        DropdownButton<String>(
          isExpanded: true,
          value: settings.method,
          items: [for (final e in methods.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => settings.save('method', v!),
        ),
        const SizedBox(height: 24),
        const Text('تصحيح رؤية الهلال لهذه الدولة'),
        SegmentedButton<int>(
          segments: [for (var i = -2; i <= 2; i++)
            ButtonSegment(value: i, label: Text(i > 0 ? '+$i' : '$i'))],
          selected: {settings.offset},
          onSelectionChanged: (v) => settings.save('offset${settings.countryIndex}', v.first),
        ),
        const SizedBox(height: 24),
        const Text('المظهر'),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('تلقائي')),
            ButtonSegment(value: ThemeMode.light, label: Text('نهاري')),
            ButtonSegment(value: ThemeMode.dark, label: Text('ليلي')),
          ],
          selected: {settings.theme},
          onSelectionChanged: (v) => settings.save('theme', v.first.index),
        ),
      ]);
}