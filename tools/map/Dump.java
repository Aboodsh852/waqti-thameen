import org.apache.lucene.index.*; import org.apache.lucene.store.*; import java.nio.file.*; import java.io.*; import java.util.*;
/** Read only. titles.tsv: book, title id, page id, text. authors.tsv: id, bio. stats: pages, characters per book. */
public class Dump { static String clean(String v){ return v==null?"":v.replaceAll("<[^>]+>","").replaceAll("[\\t\\r\\n]+"," ").trim(); }
 static long dv(NumericDocValues d,int i) throws IOException { return d!=null&&d.advanceExact(i)?d.longValue():-1; }
 public static void main(String[] a) throws Exception { String S=a[0],O=a[1];
  try (var d=FSDirectory.open(Path.of(S,"title"),NoLockFactory.INSTANCE); var r=DirectoryReader.open(d); var w=new PrintWriter(O+"/titles.tsv","UTF-8")) {
   for (var lr:r.leaves()) { var x=lr.reader(); var pg=x.getNumericDocValues("page"); var st=x.storedFields(); var live=x.getLiveDocs();
    for (int i=0;i<x.maxDoc();i++) { if(live!=null&&!live.get(i)) continue; var doc=st.document(i); String[] id=doc.get("id").split("-"); w.println(id[0]+"\t"+id[1]+"\t"+dv(pg,i)+"\t"+clean(doc.get("body"))); } } }
  try (var d=FSDirectory.open(Path.of(S,"author"),NoLockFactory.INSTANCE); var r=DirectoryReader.open(d); var w=new PrintWriter(O+"/authors.tsv","UTF-8")) {
   for (var lr:r.leaves()) { var x=lr.reader(); var st=x.storedFields(); var live=x.getLiveDocs(); for (int i=0;i<x.maxDoc();i++) { if(live!=null&&!live.get(i)) continue; var doc=st.document(i); String b=doc.get("body_store"); if(b==null) b=doc.get("body"); w.println(doc.get("id")+"\t"+clean(b)); } } }
  if (a.length>2) { long n=0,c=0,f=0; Map<String,long[]> m=new HashMap<>(); try (var d=FSDirectory.open(Path.of(S,"page"),NoLockFactory.INSTANCE); var r=DirectoryReader.open(d); var w=new PrintWriter(O+"/books.tsv","UTF-8")) {
   for (var lr:r.leaves()) { var x=lr.reader(); var st=x.storedFields(); var live=x.getLiveDocs(); for (int i=0;i<x.maxDoc();i++) { if(live!=null&&!live.get(i)) continue; var doc=st.document(i); String b=doc.get("body"),t=doc.get("foot"),id=doc.get("id"); id=id.substring(0,id.indexOf('-')); long[] q=m.computeIfAbsent(id,k->new long[3]); q[0]++; q[1]+=b==null?0:b.length(); q[2]+=t==null?0:t.length(); } }
   for (var e:m.entrySet()) w.println(e.getKey()+"\t"+e.getValue()[0]+"\t"+e.getValue()[1]+"\t"+e.getValue()[2]); } }
 } }
