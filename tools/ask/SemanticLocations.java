import java.io.*;import java.nio.*;import java.nio.file.*;import java.util.*;import java.util.zip.*;
class SemanticLocations {
  static final int D=64;
  static final class Table {
    final int[] keys;final int mask;final byte[] values;
    Table(DataInputStream stream)throws IOException{
      int n=stream.readInt(),len=Integer.highestOneBit(3*n)*2;
      keys=new int[len];mask=len-1;values=new byte[len*D];
      while(n-->0){int h=stream.readInt(),slot=find(h);keys[slot]=h;stream.readFully(values,slot*D,D);}
    }
    int find(int h){int slot=((h*0x9e3779b9)>>>8)&mask;
      while(keys[slot]!=0&&keys[slot]!=h)slot=(slot+1)&mask;return slot;}
    boolean add(int h,int weight){
      int slot=find(h);if(h==0||keys[slot]!=h)return false;
      int at=slot*D;
      for(int j=0;j<D;j++)sum[j]+=weight*values[at+j];
      return true;
    }
  }
  static Table words,grams;
  static final int[] sum=new int[D],chars=new int[40];
  static final byte[] vec=new byte[D];
  static long blank;static int length;
  static DataOutputStream vectors,signs;
  static int hash(int a,int b){int h=0;while(a<b)h=h*31+chars[a++];return h;}
  static void addTerm(){
    int n=length;length=0;
    if(n<3||n>=chars.length||words.add(word,4))return;
    int p=n>=6&&(chars[0]=='و'||chars[0]=='ف'||chars[0]=='ب')?1:0;
    if(n>=p+5&&chars[p]=='ا'&&chars[p+1]=='ل'){
      if(words.add(hash(p+2,n),3))return;
      p+=2;
    }else if(p>0&&words.add(hash(p,n),3))return;
    if(n-p>=5){
      if(words.add(hash(p,n-1),2))return;
      grams.add(hash(p,p+3),1);grams.add(hash(n-3,n),1);
    }
  }
  static void finishRow()throws IOException{
    double norm=0;long bits=0;
    for(int j=0;j<D;j++)norm+=(double)sum[j]*sum[j];
    if(norm==0)blank++;
    double factor=norm>0?125.0/Math.sqrt(norm):0;
    for(int j=0;j<D;j++){
      int x=(int)Math.rint(sum[j]*factor);
      vec[j]=(byte)x;if(x>0)bits|=1L<<j;sum[j]=0;
    }
    vectors.write(vec);signs.writeLong(bits);
  }


 static int[] map=new int[65536],letter=new int[256],head=new int[65536],link,ring=new int[64],pos=new int[64];
 static int[][] qs;static int count,word,loc;static PrintWriter out;
 static int key(int a,int b,int c){return ((a*31+b)*31+c)&65535;}
 static void flush(){
  if(words!=null)addTerm();if(word==0)return;int i=count++;ring[i&63]=word;pos[i&63]=loc;word=0;if(i<2)return;
  for(int k=head[key(ring[(i-2)&63],ring[(i-1)&63],ring[i&63])];k!=0;k=link[k]){
        int[] q=qs[k];
    // Explicit lacunae are only candidate locators. Never treat the hidden
    // portion as verified or as a vote for the words provided by a reader.
    if(q.length>4 && q[4]==42){
      for(int gap=1;gap<=3;gap++){
        int from=i+2-q.length-gap;
        if(from<0)continue;
        int m=0;
        for(;m<q.length;m++){
          if(m==4)continue;
          if(q[m]!=ring[(from+m+(m>4?gap-1:0))&63])break;
        }
        if(m==q.length)out.println((k-1)+" "+pos[from&63]+" "+loc);
      }
      continue;
    }
    int j=i+1-q.length;if(j<0)continue;int l=0;while(l<q.length&&q[l]==ring[(j+l)&63])l++;
    if(l==q.length)out.println((k-1)+" "+pos[j&63]+" "+loc);
  }
 }
 static int[] ints(String line){return Arrays.stream(line.split(" ")).mapToInt(Integer::parseInt).toArray();}
 public static void main(String[] args)throws Exception{
  Path root=Path.of(args[0]);List<String> lines=Files.readAllLines(Path.of(args[1]));
  link=new int[lines.size()];qs=new int[lines.size()][];for(int i=0;i<128;i++)letter[i]=i;int[] letters=ints(lines.get(0));for(int i=0;i<letters.length;i++)letter[i+128]=letters[i];
  for(int i=0x621;i<=0x64a;i++)map[i]=i;
  for(int i=0;i<65536;i++)if((i>=0x64b&&i<=0x65f)||i==0x670||i==0x640||i==0x621||(i>=0x610&&i<=0x61a)||(i>=0x6d6&&i<=0x6ed))map[i]=-1;
  for(char c:"أإآٱ".toCharArray())map[c]='ا';map['ة']='ه';map['ى']=map['ئ']='ي';map['ؤ']='و';
  for(int i=9;i<lines.size();i++){int id=i-8;int[] q=Arrays.stream(lines.get(i).split(" ")).mapToInt(String::hashCode).toArray();qs[id]=q;int n=q.length;if(n>64||n<3)throw new IOException();int k=key(q[n-3],q[n-2],q[n-1]);link[id]=head[k];head[k]=id;}
  out=new PrintWriter(args[2]);Inflater inf=new Inflater(true);byte[] raw=new byte[4000000],zip=new byte[2000000];
  Path dest=args.length>3?Path.of(args[3]):null;
  if(dest!=null){
    try(var f=new DataInputStream(new BufferedInputStream(Files.newInputStream(dest.resolve("projection.bin"))))){
      words=new Table(f);grams=new Table(f);
    }
  }
  for(int p=0;p<8;p++){
    if(dest!=null){
      vectors=new DataOutputStream(new BufferedOutputStream(Files.newOutputStream(dest.resolve(p+".vectors"),StandardOpenOption.CREATE_NEW),262144));
      signs=new DataOutputStream(new BufferedOutputStream(Files.newOutputStream(dest.resolve(p+".signs"),StandardOpenOption.CREATE_NEW),262144));
    }
    Path d=root.resolve(""+p);ByteBuffer buf=ByteBuffer.wrap(Files.readAllBytes(d.resolve("packs.bin"))).order(ByteOrder.LITTLE_ENDIAN);
    int[] books=ints(lines.get(1+p));int book=1,file=0,row=0;count=0;InputStream in=new BufferedInputStream(Files.newInputStream(d.resolve("pack.bin."+file)),262144);
    while(buf.hasRemaining()){
      int len=buf.getInt(),at=0;
      while(at<len){int got=in.read(zip,at,len-at);if(got<0){in.close();in=new BufferedInputStream(Files.newInputStream(d.resolve("pack.bin."+(++file))),262144);}else at+=got;}
      inf.reset();inf.setInput(zip,0,len);int n=inf.inflate(raw);if(!inf.finished())throw new IOException("block overflow");
      int fields=0;
      for(int i=0;i<n;i++){
        int c=raw[i]&255;if(c==255){int l=raw[++i]&255;c=new String(raw,i+1,l,"UTF-8").charAt(0);i+=l;}else c=letter[c];
        if(c==10){flush();if(dest!=null)finishRow();fields=0;row++;continue;}
        if(fields<4){if(c==9&&++fields==4){loc=p*100000000+row;if(book<books.length&&books[book]==row){book++;count=0;}}continue;}
        int v=map[c];if(v>0){word=word*31+v;if(dest!=null&&length<chars.length)chars[length++]=v;}else if(v==0)flush();
      }
      if(fields>0){flush();if(dest!=null)finishRow();row++;}
    }
    if(dest!=null){vectors.close();signs.close();System.out.println("empty so far "+blank);}in.close();out.flush();System.out.println(p+" "+row+" / "+books[0]);if(row!=books[0])throw new IOException("count");
  }
  out.close();if(out.checkError())throw new IOException("output failed");
 }
}
