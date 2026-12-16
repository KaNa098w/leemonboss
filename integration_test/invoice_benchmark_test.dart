import 'dart:convert';
import 'dart:io';
import 'benchmark_samples.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_ocr.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_parser.dart';
void main() {
 IntegrationTestWidgetsFlutterBinding.ensureInitialized();
 for(var i=0;i<4;i++) {
 testWidgets('benchmark sample ${i+1}', (tester) async {
 final dir=await (await getTemporaryDirectory()).createTemp('benchmark');
 try {
 final file=await File('${dir.path}/scan.jpg').writeAsBytes(base64Decode(benchmarkSamples[i]));
 final watch=Stopwatch()..start();
 final parsed=await InvoiceOcr().recognize(file.path,i==3?0:270);
 final words=<InvoiceWord>[];
 print('BENCHMARK ${i+1} ${watch.elapsed.inSeconds}s '+jsonEncode({'rows':parsed.rows.map((r)=>{'name':r.name,'code':r.code,'q':r.quantity,'p':r.price,'total':r.total,'warning':r.warning}).toList(),'total':parsed.documentTotal,'warnings':parsed.warnings}));
 print('WORDS${i+1} '+jsonEncode(words.map((w)=>{'text':w.text,'left':w.left,'top':w.top,'right':w.right,'bottom':w.bottom,'confidence':w.confidence}).toList()));
 } finally { await dir.delete(recursive:true); }
 },timeout:const Timeout(Duration(minutes:10)));
 }
}
