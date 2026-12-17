package com.linkdock.namamo;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.IBinder;
import android.provider.MediaStore;
import android.provider.DocumentsContract;
import com.yausername.aria2c.Aria2c;
import com.yausername.ffmpeg.FFmpeg;
import com.yausername.youtubedl_android.*;
import java.io.*;
import java.nio.file.Files;
import java.util.*;
import java.util.concurrent.*;
import org.json.*;

public class Downloads extends Service {
    private static final List<JSONObject> jobs = new ArrayList<>();
    private static final Set<String> running = new HashSet<>();
    private static SharedPreferences prefs;
    private static final ExecutorService workers = Executors.newFixedThreadPool(3);
    private static final YoutubeDL yt = YoutubeDL.getInstance();

    static String message(Exception e) {
        String msg = String.valueOf(e.getMessage());
        int start = msg.lastIndexOf("ERROR:");
        if(start>=0) msg=msg.substring(start+6);
        return msg.replaceAll("https?://\\S+","[link]").trim();
    }

    static synchronized void load(Context context) {
        if(prefs!=null) return;
        prefs=context.getSharedPreferences("namamo",MODE_PRIVATE);
        try {
            JSONArray saved=new JSONArray(prefs.getString("list","[]"));
            for(int i=0;i<saved.length();i++) {
                JSONObject job=saved.getJSONObject(i);
                if(active(job)) job.put("state","paused");
                jobs.add(job);
            }
        } catch(JSONException ignored) {}
    }

    static synchronized String snapshot() { return new JSONArray(jobs).toString(); }
    private static void save() { prefs.edit().putString("list",snapshot()).apply(); }
    private static boolean active(JSONObject j) {
        return Arrays.asList("queued","downloading","saving").contains(j.optString("state"));
    }
    private static void wake(Context c) {
        c.startForegroundService(new Intent(c,Downloads.class));
    }
    static synchronized void add(Context c,JSONObject job) throws Exception {
        job.put("id",UUID.randomUUID().toString()).put("state","queued");
        jobs.add(0,job);
        save();
        wake(c);
    }

    static synchronized void action(Context c,String action,String id) throws Exception {
        for(JSONObject job:new ArrayList<>(jobs)) {
            if(!id.equals(job.getString("id")) && !id.equals("all")) continue;
            String state=job.optString("state");
            if(state.equals("saving")) continue;
            if(action.equals("remove") || action.equals("clearDone") || action.equals("clearActive")) {
                if(action.equals("clearDone") && !state.equals("done")) continue;
                if(action.equals("clearActive") && state.equals("done")) continue;
                if(active(job) || running.contains(job.getString("id"))) continue;
                jobs.remove(job);
                clean(c,job.getString("id"));
            } else if(action.equals("resume") && !active(job) && !state.equals("done")) {
                job.put("state","queued").remove("error");
                wake(c);
            } else if(action.equals("pause") || action.equals("cancel")) {
                if(state.equals("done")) continue;
                job.put("state",action.equals("pause")?"paused":"cancelled");
                if(running.contains(id)) yt.destroyProcessById(id);
                else if(action.equals("cancel")) clean(c,id);
            }
        }
        save();
    }

    static String find(Context context,String link) throws Exception {
        yt.init(context);
        FFmpeg.getInstance().init(context);
        Aria2c.getInstance().init(context);
        YoutubeDLRequest r=new YoutubeDLRequest(link);
        r.addOption("--no-playlist");
        r.addOption("--dump-single-json");
        JSONObject info=new JSONObject(yt.execute(r).getOut());
        if(info.optBoolean("is_live")) throw new IOException("Choose an on-demand stream.");
        JSONObject result=new JSONObject();
        for(String field:new String[]{"title","thumbnail","duration","extractor","uploader"})
            result.put(field,info.opt(field));
        JSONArray formats=info.optJSONArray("formats");
        TreeSet<Integer> heights=new TreeSet<>(Collections.reverseOrder());
        JSONArray audio=new JSONArray();
        if(formats!=null) for(int n=0;n<formats.length();n++) {
            JSONObject f=formats.getJSONObject(n);
            if(f.optBoolean("has_drm")) continue;
            if(f.optInt("height")>0 && !"none".equals(f.optString("vcodec"))) heights.add(f.optInt("height"));
            if("none".equals(f.optString("vcodec")) && !"none".equals(f.optString("acodec")) && f.optInt("abr")>0)
                audio.put(new JSONObject().put("id",f.optString("format_id")).put("rate",f.optInt("abr")).put("ext",f.optString("ext")));
        }
        return result.put("heights",new JSONArray(heights)).put("audio",audio).toString();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
    @Override public int onStartCommand(Intent intent,int flags,int startId) {
        load(this);
        NotificationManager nm=getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("queue","Downloads",NotificationManager.IMPORTANCE_LOW));
        PendingIntent open=PendingIntent.getActivity(this,0,new Intent(this,MainActivity.class),PendingIntent.FLAG_IMMUTABLE);
        startForeground(42,new Notification.Builder(this,"queue").setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("Namamo").setContentText("Downloading media").setOngoing(true).setContentIntent(open).build());
        schedule();
        return START_NOT_STICKY;
    }
    private void schedule() {
        synchronized(Downloads.class) {
            int limit=2;
            try {limit=new JSONObject(prefs.getString("options","{}")).optInt("parallel",2);} catch(JSONException ignored) {}
            for(int i=jobs.size()-1;i>=0 && running.size()<limit;i--) {
                JSONObject job=jobs.get(i);
                if("queued".equals(job.optString("state")) && running.add(job.optString("id")))
                    workers.execute(() -> transfer(job));
            }
            if(running.isEmpty()) stopSelf();
        }
    }

    private static void clean(Context c,String id) {
        File dir=new File(c.getFilesDir(),id);
        File[] files=dir.listFiles();
        if(files!=null) for(File f:files) f.delete();
        dir.delete();
    }

    private void transfer(JSONObject job) {
        String id=job.optString("id");
        File dir=new File(getFilesDir(),id);
        try {
            synchronized(Downloads.class) {
                if(!"queued".equals(job.optString("state"))) return;
                job.put("state","downloading");
                save();
            }
            if(!dir.isDirectory() && !dir.mkdir()) throw new IOException("Cannot create download folder");
            String link=job.getString("url");
            String ext=job.getString("ext");
            int height=job.optInt("height");
            YoutubeDLRequest r=new YoutubeDLRequest(link);
            r.addOption("--no-playlist");
            r.addOption("--newline");
            r.addOption("--no-mtime");
            r.addOption("-o",new File(dir,"%(title).70s [%(id).30s].%(ext)s").getPath());
            if(job.optBoolean("clip")) {
                r.addOption("--download-sections","*"+job.getDouble("start")+"-"+job.getDouble("end"));
                r.addOption("--force-keyframes-at-cuts");
            } else if("aria2c".equals(job.optString("engine"))) r.addOption("--downloader","libaria2c.so");
            if(job.optBoolean("music")) {
                r.addOption("-f",job.optString("audioId","bestaudio/best"));
                r.addOption("--fixup","never");
                r.addOption("-x");
                if(!ext.equals("original")) {
                    r.addOption("--audio-format",ext);
                    r.addOption("--audio-quality",job.optInt("rate",192)+"K");
                }
            } else {
                if(height>0) r.addOption("-f","bestvideo[height="+height+"]+bestaudio/best[height="+height+"]/bestvideo[height="+height+"]");
                r.addOption("--merge-output-format",ext);
                r.addOption("--remux-video",ext);
            }
            yt.execute(r,id,(percent,eta,line) -> {
                synchronized(Downloads.class) {
                    try {
                        if(percent>=0) job.put("percent",Math.min(99.5,percent));
                        if(eta>=0) job.put("eta",eta);
                        if(line.contains(" at ")) job.put("speed",line.split(" at ")[1].trim().split("\\s+")[0]);
                    } catch(JSONException ignored) {}
                }
                return kotlin.Unit.INSTANCE;
            });
            synchronized(Downloads.class) {
                if(!"downloading".equals(job.optString("state"))) return;
                job.put("state","saving");
            }
            File[] files=dir.listFiles(f -> f.isFile() && !f.getName().endsWith(".part") && !f.getName().endsWith(".ytdl"));
            if(files==null || files.length!=1 || files[0].length()==0) throw new IOException("Unable to finish media conversion.");
            File file=files[0];
            Uri uri=publish(file,job.optString("folder"));
            synchronized(Downloads.class) {
                job.put("uri",uri.toString()).put("size",file.length()).put("name",file.getName())
                   .put("state","done").put("percent",100).put("time",System.currentTimeMillis());
                save();
            }
        } catch(Exception e) {
            synchronized(Downloads.class) {
                try {
                    String state=job.optString("state");
                    if(state.equals("downloading") || state.equals("saving")) job.put("state","failed").put("error",message(e));
                } catch(JSONException ignored) {}
            }
        } finally {
            synchronized(Downloads.class) {
                if(Arrays.asList("done","cancelled").contains(job.optString("state"))) clean(this,id);
                running.remove(id);
                save();
            }
            schedule();
        }
    }

    private Uri publish(File file,String folder) throws IOException {
        ContentResolver resolver=getContentResolver();
        ContentValues meta=new ContentValues();
        String mime=java.net.URLConnection.guessContentTypeFromName(file.getName());
        if(mime==null) mime="application/octet-stream";
        Uri item;
        if(folder.isEmpty()) {
            meta.put(MediaStore.MediaColumns.DISPLAY_NAME,file.getName());
            meta.put(MediaStore.MediaColumns.MIME_TYPE,mime);
            meta.put(MediaStore.MediaColumns.RELATIVE_PATH,"Download/Namamo");
            meta.put(MediaStore.MediaColumns.IS_PENDING,1);
            item=resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,meta);
        } else {
            Uri tree=Uri.parse(folder);
            Uri parent=DocumentsContract.buildDocumentUriUsingTree(tree,DocumentsContract.getTreeDocumentId(tree));
            item=DocumentsContract.createDocument(resolver,parent,mime,file.getName());
        }
        if(item==null) throw new IOException("Cannot create file");
        try {
            try(OutputStream out=resolver.openOutputStream(item)) {
                if(out==null) throw new IOException("Cannot open destination");
                Files.copy(file.toPath(),out);
            }
            if(folder.isEmpty()) {
                meta.clear();
                meta.put(MediaStore.MediaColumns.IS_PENDING,0);
                if(resolver.update(item,meta,null,null)!=1) throw new IOException("Cannot finish saving");
            }
            return item;
        } catch(Exception e) {resolver.delete(item,null,null); throw e;}
    }
}
