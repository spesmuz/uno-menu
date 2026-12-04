package uz.uno.airways;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobParameters;
import android.app.job.JobScheduler;
import android.app.job.JobService;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONObject;

/* Push without Firebase: the system wakes this job about every 15 minutes (when there is internet). It asks the server
   for messages newer than the last one seen (uno_push_feed): new dishes and news go to everyone; the day's rotation goes
   only to a waiter phone (it sends its waiter token, so the message carries that waiter's own tables). */
public class NewsJob extends JobService {
  static final int ID = 1002, OLD_ID = 1001;
  static final String CH = "uno_news", CH_ROT = "uno_rot";
  static final String URL_FEED = "https://eaxavnixuqgwashplnhz.supabase.co/rest/v1/rpc/uno_push_feed";
  static final String KEY = "sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril";

  public static void schedule(Context c) {
    try {
      JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
      if (js == null) return;
      js.cancel(OLD_ID);
      for (JobInfo j : js.getAllPendingJobs()) if (j.getId() == ID) return;
      JobInfo info = new JobInfo.Builder(ID, new ComponentName(c, NewsJob.class))
        .setPeriodic(15L * 60 * 1000)
        .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
        .setPersisted(true)
        .build();
      js.schedule(info);
    } catch (Exception e) { }
  }

  /* run one check now in the background (app start, waiter login) */
  public static void kick(final Context c) {
    new Thread(new Runnable() { public void run() { try { check(c.getApplicationContext()); } catch (Exception e) { } } }).start();
  }

  public static void cancel(Context c) {
    try { JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE); if (js != null) { js.cancel(ID); js.cancel(OLD_ID); } } catch (Exception e) { }
  }

  @Override public boolean onStartJob(final JobParameters params) {
    new Thread(new Runnable() { public void run() {
      try { check(NewsJob.this); } catch (Exception e) { }
      jobFinished(params, false);
    } }).start();
    return true;
  }

  @Override public boolean onStopJob(JobParameters params) { return true; }

  static synchronized void check(Context c) throws Exception {
    SharedPreferences app = c.getSharedPreferences("uno", Context.MODE_PRIVATE);
    SharedPreferences p = c.getSharedPreferences("uno_news", Context.MODE_PRIVATE);
    String mode = app.getString("deviceMode", "");
    boolean waiter = "waiter".equals(mode);
    String token = waiter ? app.getString("waiterToken", "") : "";
    long last = p.getLong("pushLast", -1);   // -1: never checked → the server only returns where we are
    JSONObject req = new JSONObject().put("p_after", last).put("p_token", token == null ? "" : token);
    HttpURLConnection h = (HttpURLConnection) new URL(URL_FEED).openConnection();
    h.setConnectTimeout(15000); h.setReadTimeout(15000); h.setRequestMethod("POST"); h.setDoOutput(true);
    h.setRequestProperty("apikey", KEY); h.setRequestProperty("Authorization", "Bearer " + KEY);
    h.setRequestProperty("Content-Type", "application/json");
    OutputStream os = h.getOutputStream(); os.write(req.toString().getBytes("UTF-8")); os.close();
    if (h.getResponseCode() != 200) { h.disconnect(); return; }
    InputStream in = h.getInputStream(); ByteArrayOutputStream out = new ByteArrayOutputStream(); byte[] buf = new byte[8192]; int n;
    while ((n = in.read(buf)) > 0) { out.write(buf, 0, n); if (out.size() > 500000) break; }
    in.close(); h.disconnect();
    JSONObject res = new JSONObject(out.toString("UTF-8"));
    long newLast = res.optLong("last", last);
    if (newLast != last) p.edit().putLong("pushLast", Math.max(newLast, 0)).apply();
    if (last < 0) return;
    /* restaurant tablets and the attendance / cashier screens show nothing */
    if (app.getBoolean("kiosk", false) && !waiter) return;
    if ("att".equals(mode) || "kassa".equals(mode)) return;
    JSONArray items = res.optJSONArray("items"); if (items == null || items.length() == 0) return;
    boolean ru = "ru".equals(app.getString("lang", "")) || ("".equals(app.getString("lang", "")) && "ru".equals(Locale.getDefault().getLanguage()));
    int shown = 0, more = 0;
    for (int i = 0; i < items.length(); i++) {           // newest first
      JSONObject it = items.getJSONObject(i);
      String kind = it.optString("kind");
      String title = ru ? it.optString("title_ru", "") : ""; if (title.isEmpty()) title = it.optString("title", "UNO Airways");
      String body = ru ? it.optString("body_ru", "") : ""; if (body.isEmpty()) body = it.optString("body", "");
      if ("rot".equals(kind)) { show(c, CH_ROT, 7000, title, body, true); continue; }
      if (shown < 3) { show(c, CH, 5000 + (int) (it.optLong("id") % 1000), title, body, false); shown++; } else more++;
    }
    if (more > 0) show(c, CH, 5999, ru ? "UNO Airways" : "UNO Airways", ru ? ("И ещё " + more + " новостей — откройте приложение") : ("Yana " + more + " ta yangilik — ilovani oching"), false);
  }

  static void show(Context c, String ch, int id, String title, String text, boolean rot) {
    NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
    if (nm == null) return;
    Notification.Builder b;
    if (Build.VERSION.SDK_INT >= 26) {
      nm.createNotificationChannel(rot ? new NotificationChannel(CH_ROT, "Rotatsiya (ofitsiantlar)", NotificationManager.IMPORTANCE_HIGH)
                                       : new NotificationChannel(CH, "Yangi taomlar va yangiliklar", NotificationManager.IMPORTANCE_DEFAULT));
      b = new Notification.Builder(c, ch);
    } else b = new Notification.Builder(c);
    Intent open = new Intent(c, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
    if (!rot) open.putExtra("tab", "profile");
    PendingIntent tap = PendingIntent.getActivity(c, rot ? 9 : 8, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    b.setSmallIcon(android.R.drawable.ic_popup_reminder).setContentTitle(title).setContentText(text)
     .setStyle(new Notification.BigTextStyle().bigText(text)).setAutoCancel(true).setContentIntent(tap);
    if (Build.VERSION.SDK_INT < 26) b.setDefaults(Notification.DEFAULT_ALL);
    try { nm.notify(id, b.build()); } catch (Exception e) { }
  }
}
