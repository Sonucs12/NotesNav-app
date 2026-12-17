import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  test('library stores only account-scoped references and preserves nested folders',()async{
    SharedPreferences.setMockInitialValues({});
    final guest=LibraryStore(null), a=LibraryStore('a'), b=LibraryStore('b');
    const entries=[
      LibraryEntry(id:'f',parent:'',name:'Semester'),
      LibraryEntry(id:'s',parent:'f',name:'Subject'),
      LibraryEntry(id:'p',parent:'s',name:'Notes.pdf',uri:'content://example/pdf',size:2048),
    ];
    await a.save(entries);
    expect(await guest.load(),isEmpty);
    expect(await b.load(),isEmpty);
    final restored=await LibraryStore('a').load();
    expect(restored.last.uri,'content://example/pdf');
    expect(libraryDescendants(restored,'f'),{'f','s','p'});
    final moved=restored.last.copy(parent:'',name:'Renamed.pdf');
    expect(moved.uri,restored.last.uri);
    expect(moved.parent,'');
    await guest.save([moved]);
    await a.save([]);
    expect((await guest.load()).single.uri,'content://example/pdf');
  });
}
