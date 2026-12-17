package com.linkdock.namamo;

import android.content.*;
import android.net.Uri;
import android.os.Build;
import android.provider.DocumentsContract;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import org.json.*;
import java.util.concurrent.Executors;
import java.util.concurrent.ExecutorService;

public class MainActivity extends FlutterActivity {
    private final ExecutorService analysis = Executors.newSingleThreadExecutor();
    private MethodChannel.Result picker;

    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        Downloads.load(this);
        SharedPreferences prefs = getSharedPreferences("namamo", MODE_PRIVATE);
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "namamo").setMethodCallHandler((call, reply) -> {
            try {
                String arg = (String) call.arguments;
                switch (call.method) {
                    case "prefs": reply.success(prefs.getString("options","{}")); return;
                    case "save": prefs.edit().putString("options",arg).apply(); break;
                    case "jobs": reply.success(Downloads.snapshot()); return;
                    case "find":
                        analysis.execute(() -> {
                            try {
                                String media = Downloads.find(getApplicationContext(),arg);
                                runOnUiThread(() -> reply.success(media));
                            } catch(Exception e) {
                                runOnUiThread(() -> reply.error("analysis",Downloads.message(e),null));
                            }
                        });
                        return;
                    case "start":
                        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0)
                            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 42);
                        Downloads.add(this,new JSONObject(arg));
                        break;
                    case "folder":
                        picker = reply;
                        startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), 12);
                        return;
                    case "open":
                        Uri file = Uri.parse(arg);
                        Intent player = new Intent(Intent.ACTION_VIEW).setDataAndType(file,getContentResolver().getType(file));
                        startActivity(player.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
                        break;
                    case "show":
                        if (arg.isEmpty()) startActivity(new Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS));
                        else {
                            Uri tree = Uri.parse(arg);
                            Uri doc = DocumentsContract.buildDocumentUriUsingTree(tree,DocumentsContract.getTreeDocumentId(tree));
                            startActivity(new Intent(Intent.ACTION_VIEW).setDataAndType(doc,DocumentsContract.Document.MIME_TYPE_DIR)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
                        }
                        break;
                    default: Downloads.action(this,call.method,arg);
                }
                reply.success(null);
            } catch(Exception e) { reply.error("android",Downloads.message(e),null); }
        });
    }

    @Override protected void onActivityResult(int request,int result,Intent data) {
        super.onActivityResult(request,result,data);
        if(request!=12 || picker==null) return;
        try {
            Uri uri = result==RESULT_OK && data!=null ? data.getData() : null;
            if(uri!=null) getContentResolver().takePersistableUriPermission(uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
            picker.success(uri==null ? null : uri.toString());
        } catch(Exception e) { picker.error("folder",e.getMessage(),null); }
        picker=null;
    }

    @Override protected void onDestroy() {
        analysis.shutdown();
        super.onDestroy();
    }
}
