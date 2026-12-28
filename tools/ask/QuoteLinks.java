import java.io.*;import java.nio.*;import java.nio.file.*;import java.util.*;import java.util.zip.*;
class QuoteLinks {
  static final int[] map=new int[65536],letter=new int[256],ring=new int[64],pos=new int[64];
  static final boolean[] cues=new boolean[65536];
  static final Set<Integer> verbs=new HashSet<>();
  static final Set<String> names=new HashSet<>();
  static final long[] postings=new long[48000000];
  static int size,count,word,loc,from,to,offset=4;

  static void flush(){
    if(word==0)return;
    int i=count++;ring[i&63]=word;pos[i&63]=loc;word=0;
    if(i>=from+offset && i<=to+offset){
      int tag=1;
      for(int j=i-offset;j<=i;j++)tag=31*tag+ring[j&63];
      if(size>=postings.length)throw new IllegalStateException("Posting budget exceeded");
      postings[size++]=((long)(tag^Integer.MIN_VALUE)<<32)|(pos[(i-offset)&63]&0xffffffffL);
    }
    for(int len=1;len<=5 && len<=i;len++){
      int cue=ring[(i-len)&63];
      if(!cues[cue&65535]||!verbs.contains(cue))continue;
      StringBuilder key=new StringBuilder();
      for(int j=i-len+1;j<=i;j++)key.append(ring[j&63]).append('/');
      if(names.contains(key.toString())){from=i+1;to=i+5;break;}
    }
  }
  static void save(Path dest,int edition)throws IOException{
    Arrays.sort(postings,0,size);
    int n=0;
    for(int j=0;j<size;j++)if(n==0||postings[n-1]!=postings[j])postings[n++]=postings[j];
    try(DataOutputStream out=new DataOutputStream(new BufferedOutputStream(Files.newOutputStream(dest,StandardOpenOption.CREATE_NEW)))){
      out.writeInt(offset==2?0x51544c33:0x51544c31);out.writeInt(edition);
      int cursor=0;
      for(int i=0;i<=4096;i++){
        while(cursor<n&&((((int)(postings[cursor]>>>32))^Integer.MIN_VALUE)>>>20)<i)cursor++;
        out.writeInt(cursor);
      }
      for(int i=0;i<n;i++)out.writeLong(postings[i]^Long.MIN_VALUE);
    }
    System.out.println("postings "+n);
  }
 static int[] ints(String line){return Arrays.stream(line.split(" ")).mapToInt(Integer::parseInt).toArray();}
 public static void main(String[] args)throws Exception{
  if(args.length==5 && args[4].equals("--trigrams"))offset=2;
  Path root=Path.of(args[0]);List<String> lines=Files.readAllLines(Path.of(args[1]));
  for(int i=0;i<128;i++)letter[i]=i;int[] letters=ints(lines.get(0));for(int i=0;i<letters.length;i++)letter[i+128]=letters[i];
  for(int i=0x621;i<=0x64a;i++)map[i]=i;
  for(int i=0;i<65536;i++)if((i>=0x64b&&i<=0x65f)||i==0x670||i==0x640||i==0x621||(i>=0x610&&i<=0x61a)||(i>=0x6d6&&i<=0x6ed))map[i]=-1;
  for(char c:"أإآٱ".toCharArray())map[c]='ا';map['ة']='ه';map['ى']=map['ئ']='ي';map['ؤ']='و';
  for(String s:lines.get(9).split(" ")){int h=s.hashCode();cues[h&65535]=true;verbs.add(h);}
  for(int j=10;j<lines.size();j++){
    StringBuilder key=new StringBuilder();
    for(String s:lines.get(j).split(" "))key.append(s.hashCode()).append('/');
    names.add(key.toString());
  }
  Inflater inf=new Inflater(true);byte[] raw=new byte[4000000],zip=new byte[2000000];
  for(int p=0;p<8;p++){
    Path d=root.resolve(""+p);ByteBuffer buf=ByteBuffer.wrap(Files.readAllBytes(d.resolve("packs.bin"))).order(ByteOrder.LITTLE_ENDIAN);
    int[] books=ints(lines.get(1+p));int book=1,file=0,row=0;count=0;from=to=-10;InputStream in=new BufferedInputStream(Files.newInputStream(d.resolve("pack.bin."+file)),262144);
    while(buf.hasRemaining()){
      int len=buf.getInt(),at=0;
      while(at<len){int got=in.read(zip,at,len-at);if(got<0){in.close();in=new BufferedInputStream(Files.newInputStream(d.resolve("pack.bin."+(++file))),262144);}else at+=got;}
      inf.reset();inf.setInput(zip,0,len);int n=inf.inflate(raw);if(!inf.finished())throw new IOException("block overflow");
      int fields=0;
      for(int i=0;i<n;i++){
        int c=raw[i]&255;if(c==255){int l=raw[++i]&255;c=new String(raw,i+1,l,"UTF-8").charAt(0);i+=l;}else c=letter[c];
        if(c==10){flush();fields=0;row++;continue;}
        if(fields<4){if(c==9&&++fields==4){loc=p*100000000+row;if(book<books.length&&books[book]==row){book++;count=0;from=to=-10;}}continue;}
        int v=map[c];if(v>0)word=word*31+v;else if(v==0)flush();
      }
      if(fields>0){flush();row++;}
    }
    in.close();System.out.println(p+" "+row+" / "+books[0]);if(row!=books[0])throw new IOException("count");
  }
  save(Path.of(args[2]),Integer.parseUnsignedInt(args[3]));
 }
}


