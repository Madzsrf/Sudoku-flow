import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

void main() => runApp(const SudokuApp());

class SudokuApp extends StatelessWidget {
  const SudokuApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'Sudoku Flow',
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    home: const Game(),
  );
}

const levels = ['Easy','Medium','Hard','Expert'];
final rng = Random();
bool peer(int a, int b) => a != b && (a~/9 == b~/9 || a%9 == b%9 ||
  (a~/27 == b~/27 && (a%9)~/3 == (b%9)~/3));
List<int> candidates(List<int> b, int i) => [
  for (int n=1;n<=9;n++) if (!List.generate(81,(j)=>j).any((j)=>peer(i,j)&&b[j]==n)) n
];
// Count solutions up to two, using minimum remaining values.
int countSolutions(List<int> b, int limit) {
  int best=-1; List<int> opts=[];
  for(int i=0;i<81;i++) {
    if(b[i]!=0) continue;
    final c=candidates(b,i);
    if(c.isEmpty) return 0;
    if(best<0 || c.length<opts.length) {best=i; opts=c;}
    if(opts.length==1) break;
  }
  if(best<0) return 1;
  int total=0;
  for(final n in opts) {
    b[best]=n; total+=countSolutions(b,limit-total); b[best]=0;
    if(total>=limit) break;
  }
  return total;
}
List<int> makeSolution() {
  // Randomized valid pattern, with shuffled bands, stacks, rows and columns.
  List<int> order() {
    final groups=[0,1,2]..shuffle(rng);
    return [for(final g in groups) for(final k in ([0,1,2]..shuffle(rng))) g*3+k];
  }
  final rows=order(), cols=order(), nums=[1,2,3,4,5,6,7,8,9]..shuffle(rng);
  return [for(final r in rows) for(final c in cols) nums[(r*3+r~/3+c)%9]];
}
List<int> makePuzzle(List<int> solution, int level) {
  final b=List<int>.from(solution);
  final order=List.generate(81,(i)=>i)..shuffle(rng);
  int removed=0;
  for(final i in order) {
    if(removed >= [36,43,49,54][level]) break;
    final old=b[i]; b[i]=0;
    if(countSolutions(b,2)!=1) {b[i]=old;} else {removed++;}
  }
  return b;
}

class Game extends StatefulWidget {
  const Game({super.key});
  @override State<Game> createState()=>_GameState();
}
class _GameState extends State<Game> with WidgetsBindingObserver {
  List<int> solution=[], clues=[], board=[];
  List<Set<int>> notes=List.generate(81,(_)=> <int>{});
  final history=<Map<String,dynamic>>[];
  int level=0, selected=-1, seconds=0, mistakes=0, hints=0, score=0, wins=0, best=0;
  bool pencil=false, paused=false, won=false, ready=false, active=true;
  Timer? timer;
  SharedPreferences? prefs;
  Color bg=const Color(0xff101426), primary=const Color(0xff7965ed),
    secondary=const Color(0xff35c8c2), cell=const Color(0xff242b43),
    ink=const Color(0xfff5f3ff), accent=const Color(0xffefad69);
  bool gradient=true, motion=true;
  @override void initState() {
    super.initState(); WidgetsBinding.instance.addObserver(this); load();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    active=state==AppLifecycleState.resumed;
    if(!active && ready) save();
  }
  @override void dispose() {timer?.cancel(); WidgetsBinding.instance.removeObserver(this); super.dispose();}
  Future<void> load() async {
    prefs=await SharedPreferences.getInstance();
    final raw=prefs!.getString('game');
    try {
      if(raw==null) throw const FormatException();
      final m=jsonDecode(raw) as Map<String,dynamic>;
      List<int> ints(dynamic x)=>List<int>.from(x as List);
      solution=ints(m['solution']); clues=ints(m['clues']); board=ints(m['board']);
      if(solution.length!=81||clues.length!=81||board.length!=81) throw const FormatException();
      notes=(m['notes'] as List).map((x)=>ints(x).toSet()).toList();
      level=m['level']; seconds=m['seconds']; mistakes=m['mistakes']; hints=m['hints'];
      score=m['score']; wins=m['wins']; best=m['best']; won=m['won'];
      final colors=ints(m['colors']);
      bg=Color(colors[0]); primary=Color(colors[1]); secondary=Color(colors[2]);
      cell=Color(colors[3]); ink=Color(colors[4]); accent=Color(colors[5]);
      gradient=m['gradient']; motion=m['motion'];
    } catch (_) {newGame(0);}
    if(!mounted) return;
    setState(()=>ready=true);
    timer=Timer.periodic(const Duration(seconds:1),(_){
      if(active && !paused && !won && mounted) {
        setState(()=>seconds++); if(seconds%10==0) save();
      }
    });
  }
  void save() {
    if(prefs==null || board.length!=81) return;
    prefs!.setString('game',jsonEncode({
      'solution':solution,'clues':clues,'board':board,
      'notes':notes.map((x)=>x.toList()).toList(),'level':level,'seconds':seconds,
      'mistakes':mistakes,'hints':hints,'score':score,'wins':wins,'best':best,'won':won,
      'colors':[bg.value,primary.value,secondary.value,cell.value,ink.value,accent.value],
      'gradient':gradient,'motion':motion
    }));
  }
  void newGame(int l) {
    level=l; solution=makeSolution(); clues=makePuzzle(solution,l); board=List.of(clues);
    notes=List.generate(81,(_)=><int>{}); history.clear(); selected=-1;
    seconds=0; mistakes=0; hints=0; won=false; paused=false; pencil=false;
    if(ready) {setState((){}); save();}
  }
  String get time=>'${(seconds~/60).toString().padLeft(2,'0')}:${(seconds%60).toString().padLeft(2,'0')}';
  void snapshot() {
    history.add({'board':List<int>.of(board),'notes':notes.map((x)=>Set<int>.of(x)).toList()});
    if(history.length>100) history.removeAt(0);
  }
  void undo() {
    if(history.isEmpty||won||paused) return;
    final h=history.removeLast();
    setState((){board=h['board'] as List<int>; notes=h['notes'] as List<Set<int>>;});
    save();
  }
  void enter(int n,{bool hint=false}) {
    if(selected<0||clues[selected]!=0||paused||won) return;
    final i=selected;
    if(!hint && pencil && n!=0) {
      if(board[i]!=0) return;
      snapshot(); setState((){if(!notes[i].remove(n)) notes[i].add(n);}); save(); return;
    }
    if(board[i]==n) return;
    snapshot();
    setState((){
      board[i]=n; notes[i].clear();
      if(hint) hints++;
      if(n!=0 && n!=solution[i]) mistakes++;
      if(n==solution[i]) {
        for(int j=0;j<81;j++) {if(peer(i,j)) notes[j].remove(n);}
      }
      if(List.generate(81,(j)=>board[j]==solution[j]).every((x)=>x)) {
        won=true; wins++;
        final points=max(100,(level+1)*1000-seconds*2-mistakes*100-hints*150);
        score+=points; if(best==0||seconds<best) best=seconds;
      }
    }); save();
    if(won) showDialog<void>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Puzzle complete! 🎉'),content:Text('Time $time · $mistakes mistakes · $hints hints\nTotal score: $score'),
      actions:[TextButton(onPressed:(){Navigator.pop(c);chooseLevel();},child:const Text('New game'))]));
  }
  void hint() {
    if(paused||won) return;
    final empty=[for(int i=0;i<81;i++) if(board[i]!=solution[i]&&clues[i]==0) i];
    if(empty.isEmpty) return;
    final i=empty.first;
    setState(()=>selected=i);
    enter(solution[i],hint:true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Hint: row ${i~/9+1}, column ${i%9+1} is ${solution[i]}.'),duration:const Duration(seconds:3)));
  }
  void autoNotes() {
    if(paused||won) return;
    snapshot(); setState((){
      // Ignore incorrect entries when calculating candidates.
      final clean=[for(int i=0;i<81;i++) board[i]==solution[i]?board[i]:0];
      for(int i=0;i<81;i++) {
        if(board[i]==0) notes[i]=candidates(clean,i).toSet();
      }
    }); save();
  }
  Future<void> chooseLevel() async {
    final l=await showDialog<int>(context:context,builder:(c)=>SimpleDialog(
      title:const Text('New game'), children:[
        for(int i=0;i<4;i++) SimpleDialogOption(onPressed:()=>Navigator.pop(c,i),child:Text(levels[i]))
      ]));
    if(l!=null && mounted) newGame(l);
  }
  Future<void> stats() async {
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Statistics'),content:Text('Total score: $score\nGames completed: $wins\nBest time (all levels): ${best==0?'—':'${best~/60}m ${best%60}s'}'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Close'))]));
  }
  Future<void> themes() async {
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,
      builder:(c)=>StatefulBuilder(builder:(c,refresh)=>SafeArea(child:SingleChildScrollView(
        padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Theme Studio',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
          for(final name in ['Background','Primary','Secondary','Cells','Text','Accent'])
            ListTile(title:Text(name),trailing:CircleAvatar(backgroundColor:colorFor(name)),
              onTap:() async {
                final result=await pickColor(colorFor(name));
                if(result!=null && mounted) {setState(()=>setColor(name,result)); save(); refresh((){});}
              }),
          SwitchListTile(title:const Text('Gradient background'),value:gradient,onChanged:(v){setState(()=>gradient=v);save();refresh((){});}),
          SwitchListTile(title:const Text('Animations'),value:motion,onChanged:(v){setState(()=>motion=v);save();refresh((){});}),
          TextButton(onPressed:(){setState((){
            bg=const Color(0xff101426);primary=const Color(0xff7965ed);secondary=const Color(0xff35c8c2);
            cell=const Color(0xff242b43);ink=const Color(0xfff5f3ff);accent=const Color(0xffefad69);gradient=true;motion=true;
          });save();refresh((){});},child:const Text('Restore defaults')),
        ])))));
  }
  Color colorFor(String n)=>switch(n){'Background'=>bg,'Primary'=>primary,'Secondary'=>secondary,'Cells'=>cell,'Text'=>ink,_=>accent};
  void setColor(String n,Color v) {
    switch(n){case 'Background':bg=v;break;case 'Primary':primary=v;break;case 'Secondary':secondary=v;break;case 'Cells':cell=v;break;case 'Text':ink=v;break;default:accent=v;}
  }
  Future<Color?> pickColor(Color initial) async {
    HSVColor hsv=HSVColor.fromColor(initial);
    return showDialog<Color>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>
      AlertDialog(title:const Text('Choose color'),content:Column(mainAxisSize:MainAxisSize.min,children:[
        Container(height:55,width:double.infinity,color:hsv.toColor()),
        for(final label in ['Hue','Saturation','Brightness']) ...[
          Text(label),Slider(value:label=='Hue'?hsv.hue:label=='Saturation'?hsv.saturation:hsv.value,
            max:label=='Hue'?360:1,onChanged:(v)=>update((){
              hsv=label=='Hue'?hsv.withHue(v):label=='Saturation'?hsv.withSaturation(v):hsv.withValue(v);
            }))
        ]
      ]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
        TextButton(onPressed:()=>Navigator.pop(c,hsv.toColor()),child:const Text('Apply'))])));
  }
  Widget tool(IconData icon,String label,VoidCallback action,{bool on=false})=>Expanded(
    child:Padding(padding:const EdgeInsets.all(3),child:Material(
      color:on?primary:cell,borderRadius:BorderRadius.circular(14),
      child:InkWell(borderRadius:BorderRadius.circular(14),onTap:action,child:Padding(
        padding:const EdgeInsets.symmetric(vertical:10),child:Column(children:[
          Icon(icon,color:ink,size:22),const SizedBox(height:3),Text(label,style:TextStyle(color:ink,fontSize:11))
        ]))))));
  Widget boardCell(int i) {
    final n=board[i], fixed=clues[i]!=0, sel=i==selected;
    final related=selected>=0 && (peer(i,selected) || (n!=0&&n==board[selected]));
    final wrong=n!=0&&n!=solution[i];
    final color=sel?primary:wrong?Color.lerp(cell,Colors.red,.35)!:related?Color.lerp(cell,secondary,.20)!:cell;
    return Semantics(label:'Row ${i~/9+1}, column ${i%9+1}, ${n==0?'empty':n}',button:true,
      child:GestureDetector(onTap:(){if(!paused&&!won) setState(()=>selected=i);},
        child:AnimatedContainer(duration:Duration(milliseconds:motion?180:0),
          decoration:BoxDecoration(color:color,border:Border(
            right:BorderSide(color:i%9==8||i%9==2||i%9==5?secondary.withOpacity(.8):ink.withOpacity(.15),width:i%9==8||i%9==2||i%9==5?1.6:.5),
            bottom:BorderSide(color:i~/9==8||i~/9==2||i~/9==5?secondary.withOpacity(.8):ink.withOpacity(.15),width:i~/9==8||i~/9==2||i~/9==5?1.6:.5))),
          child:Center(child:n!=0?FittedBox(child:Text('$n',style:TextStyle(fontSize:24,
            fontWeight:fixed?FontWeight.w700:FontWeight.w500,color:wrong?Colors.redAccent:fixed?ink:secondary))):
            GridView.count(crossAxisCount:3,physics:const NeverScrollableScrollPhysics(),padding:EdgeInsets.zero,
              children:[for(int k=1;k<=9;k++) Center(child:Text(notes[i].contains(k)?'$k':'',
                style:TextStyle(color:ink.withOpacity(.8),fontSize:9)))])
          ))));
  }
  @override Widget build(BuildContext context) {
    if(!ready) return const Scaffold(body:Center(child:CircularProgressIndicator()));
    return Scaffold(backgroundColor:bg,body:Container(
      decoration:BoxDecoration(gradient:gradient?LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
        colors:[bg,Color.lerp(bg,primary,.22)!,bg]):null),
      child:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:540),
        child:SingleChildScrollView(padding:const EdgeInsets.all(12),child:Column(children:[
          Row(children:[
            Expanded(child:Text('Sudoku Flow',style:TextStyle(color:ink,fontSize:27,fontWeight:FontWeight.bold))),
            IconButton(tooltip:'Statistics',onPressed:stats,icon:Icon(Icons.bar_chart,color:ink)),
            IconButton(tooltip:'Theme Studio',onPressed:themes,icon:Icon(Icons.palette_outlined,color:ink))
          ]),
          Row(children:[
            Expanded(child:Text(levels[level],style:TextStyle(color:secondary,fontWeight:FontWeight.bold))),
            Text(time,style:TextStyle(color:ink,fontSize:18)),
            IconButton(tooltip:paused?'Resume':'Pause',onPressed:(){setState(()=>paused=!paused);save();},
              icon:Icon(paused?Icons.play_arrow:Icons.pause,color:ink))
          ]),
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
            Text('Score $score',style:TextStyle(color:ink)),
            Text('Mistakes $mistakes',style:TextStyle(color:ink)),
            Text('Hints $hints',style:TextStyle(color:ink))
          ]),
          const SizedBox(height:12),
          AspectRatio(aspectRatio:1,child:ClipRRect(borderRadius:BorderRadius.circular(12),
            child:paused?ColoredBox(color:cell,child:Center(child:Text('Paused',style:TextStyle(color:ink)))):
              GridView.builder(physics:const NeverScrollableScrollPhysics(),padding:EdgeInsets.zero,
                gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:9),
                itemCount:81,itemBuilder:(_,i)=>boardCell(i)))),
          const SizedBox(height:10),
          Row(children:[
            tool(Icons.undo,'Undo',undo),tool(Icons.backspace_outlined,'Erase',()=>enter(0)),
            tool(Icons.edit,'Notes',(){setState(()=>pencil=!pencil);},on:pencil),
            tool(Icons.lightbulb_outline,'Hint',hint)
          ]),
          Row(children:[
            tool(Icons.auto_awesome,'Auto notes',autoNotes),
            tool(Icons.refresh,'New game',chooseLevel)
          ]),
          const SizedBox(height:8),
          Row(children:[for(int n=1;n<=9;n++) Expanded(child:Padding(padding:const EdgeInsets.all(2),
            child:Material(color:primary,borderRadius:BorderRadius.circular(10),
              child:InkWell(onTap:()=>enter(n),borderRadius:BorderRadius.circular(10),
                child:Padding(padding:const EdgeInsets.symmetric(vertical:13),child:FittedBox(child:Text('$n',
                  style:TextStyle(color:ink,fontSize:22,fontWeight:FontWeight.bold))))))))]),
          if(won) Text('Completed!',style:TextStyle(color:accent,fontSize:22))
        ])))))));
  }
}
