package com.smartfamily.grocerylist

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.time.*
import java.time.temporal.ChronoUnit

class MainActivity : FlutterActivity() {
    override fun onStart() {
        super.onStart()
        GrocerySyncJob.foreground = true
    }
    override fun onStop() {
        GrocerySyncJob.foreground = false
        super.onStop()
    }
    private var bridge: MethodChannel? = null
    private var response: MethodChannel.Result? = null
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        bridge = MethodChannel(engine.dartExecutor.binaryMessenger, "com.smartfamily.grocerylist/device")
        bridge!!.setMethodCallHandler { call, result ->
            when(call.method) {
                "permission" -> {
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        if(response != null) result.success(false) else {
                            response = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 721)
                        }
                    } else result.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
                }
                "pending" -> {
                    val route = intent.getStringExtra("groceryRoute")
                    val house = intent.getStringExtra("groceryHouse")
                    intent.removeExtra("groceryRoute")
                    result.success(if (route != null && house != null) "$house|$route" else null)
                }
                "awake" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                "background" -> {
                    GrocerySyncJob.configure(this,call.arguments == true)
                    result.success(null)
                }
                "schedule" -> {
                    GroceryAlarm.replace(this,call.arguments as String)
                    result.success(null)
                }
                "notify" -> {
                    GroceryAlarm.show(this, JSONObject(call.arguments as String))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bridge?.invokeMethod("open",null)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode,permissions,grantResults)
        if(requestCode==721) {
            response?.success(grantResults.firstOrNull()==PackageManager.PERMISSION_GRANTED)
            response=null
        }
    }
}

class GroceryAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val data = saved(context)
        val fired = intent.data?.lastPathSegment
        for (i in 0 until data.length()) {
            val a = data.getJSONObject(i)
            if (fired==null || fired==a.getString("id")) {
                if (fired!=null) show(context,a)
                schedule(context,a)
            }
        }
    }
    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("localSchedules",Context.MODE_PRIVATE)
        private fun saved(c: Context) = JSONArray(prefs(c).getString("alarms","[]"))
        private fun alarm(c: Context,a: JSONObject): PendingIntent {
            val intent=Intent(c,GroceryAlarm::class.java).setData(Uri.parse("grocery://alarm/"+a.getString("id")))
            return PendingIntent.getBroadcast(c,0,intent,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        fun replace(c: Context, json: String) {
            val old=saved(c)
            val data=JSONArray(json)
            val manager=c.getSystemService(AlarmManager::class.java)
            for (i in 0 until old.length()) {
                val prior=old.getJSONObject(i)
                if ((0 until data.length()).none {data.getJSONObject(it).getString("id")==prior.getString("id")}) manager.cancel(alarm(c,prior))
            }
            prefs(c).edit().putString("alarms",json).apply()
            for(i in 0 until data.length()) schedule(c,data.getJSONObject(i))
        }
        private fun schedule(c: Context,a: JSONObject) {
            val zone=ZoneId.systemDefault()
            val start=LocalDateTime.parse(a.getString("start"))
            val now=ZonedDateTime.now(zone)
            val rule=a.getString("rule")
            var due=start.atZone(zone)
            if (!due.isAfter(now)) {
                if (rule=="Once") return
                val step=when(rule) {
                    "Monthly" -> ChronoUnit.MONTHS
                    "Weekly" -> ChronoUnit.WEEKS
                    else -> ChronoUnit.DAYS
                }
                var n=step.between(start,now.toLocalDateTime()).coerceAtLeast(0)
                due=start.plus(n,step).atZone(zone)
                while(!due.isAfter(now)) due=start.plus(++n,step).atZone(zone)
            }
            c.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,due.toInstant().toEpochMilli(),alarm(c,a))
        }
        fun show(c: Context,a: JSONObject) {
            val nm=c.getSystemService(NotificationManager::class.java)
            val channel=when(a.optString("type")) {
                "Budget" -> "Budget alerts"
                "Family" -> "Family activity"
                else -> "Shopping reminders"
            }
            nm.createNotificationChannel(NotificationChannel(channel,channel,NotificationManager.IMPORTANCE_DEFAULT))
            if (!nm.areNotificationsEnabled()) return
            val intent=Intent(c,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra("groceryRoute",a.getString("route")).putExtra("groceryHouse",a.getString("house"))
            val id=a.getString("id").hashCode()
            val pending=PendingIntent.getActivity(c,id,intent,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val notice=Notification.Builder(c,channel).setSmallIcon(R.drawable.notify_basket)
                .setContentTitle(a.getString("name")).setContentText(a.optString("message"))
                .setAutoCancel(true).setContentIntent(pending).setVisibility(Notification.VISIBILITY_PRIVATE).build()
            try {nm.notify(id,notice)} catch (_: SecurityException) {return}
        }
    }
}
