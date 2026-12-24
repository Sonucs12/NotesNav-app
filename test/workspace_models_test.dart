import 'package:flutter_test/flutter_test.dart';
import '../lib/features/workspace/models/workspace_models.dart';
import '../lib/models/note_models.dart';
import '../lib/services/web_resource_search.dart';

void main(){
  test('catalog keeps its access metadata when Drive resource overlaps',(){
    const note=PdfNote(id:'n',title:'Notes',driveUrl:'https://drive.google.com/file/d/abcdefgh123/view',isPremium:true);
    const web=WebResource(title:'Duplicate',url:'https://drive.google.com/uc?id=abcdefgh123',
      sourceUrl:'https://example.edu/notes',publisher:'University',official:true,type:'notes',format:'pdf',tags:'');
    final rows=mergeWorkspaceResources([WorkspaceResource.external(web,WorkspaceCategory.notes),WorkspaceResource.catalog(note)]);
    expect(rows.length,1);
    expect(rows.single.note?.isPremium,true);
  });
  test('profile round trip and syllabus progress',(){
    const p=WorkspaceProfile(university:'University',course:'BTech',branch:'CSE',semester:'4',
      subjects:[HierarchyItem(id:'s',name:'OS')],semesterId:'sem');
    final copy=WorkspaceProfile.fromJson(p.toJson());
    expect(copy.identity,p.identity);
    expect(copy.subjects.single.id,'s');
    expect(SyllabusUnit.fromJson(const SyllabusUnit('Unit 1',completed:true).toJson()).completed,true);
  });
}
