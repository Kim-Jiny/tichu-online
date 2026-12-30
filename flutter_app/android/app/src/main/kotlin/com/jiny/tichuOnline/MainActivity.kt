package com.jiny.tichuOnline

import android.content.ComponentName
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // Deep-link into this app's own settings page, so a user who denied the
    // camera can actually get to the switch. url_launcher can do this on iOS
    // (app-settings:) but has no equivalent on Android, and pulling in a
    // permissions plugin for one intent would mean another pod on a project
    // that has already lost time to CocoaPods conflicts.
    private val channel = "com.jiny.tichuOnline/app_settings"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                if (call.method == "openAppSettings") {
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, iconChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "get" -> result.success(pendingIcon() ?: enabledIcon())
                    "set" -> {
                        val name = call.arguments as? String
                        if (name != null && name in icons) {
                            iconPrefs().edit().putString("pending", name).apply()
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Changing the launcher alias can make Android close the app, so a choice
    // is only remembered while the app is in front and applied once it leaves.
    private val iconChannel = "com.jiny.tichuOnline/app_icon"

    private val icons = mapOf(
        "default" to "IconDefault",
        "gold" to "IconGold",
        "orange" to "IconOrange",
        "swift" to "IconSwift",
        "lucky" to "IconLucky",
        "crest" to "IconCrest",
        "hand" to "IconHand",
        "four" to "IconFour",
        "club" to "IconClub",
    )

    private fun iconPrefs() = getSharedPreferences("app_icon", MODE_PRIVATE)

    private fun pendingIcon(): String? = iconPrefs().getString("pending", null)

    private fun iconComponent(alias: String) =
        ComponentName(packageName, "${MainActivity::class.java.name.substringBeforeLast('.')}.$alias")

    // A chosen icon wins over the default, which a debug build leaves on too.
    private fun enabledIcon(): String = icons.entries.firstOrNull {
        it.key != "default" &&
            packageManager.getComponentEnabledSetting(iconComponent(it.value)) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    }?.key ?: "default"

    // `flutter run` always starts IconDefault, so a debug build never switches
    // it off (it shows two launcher icons while another one is chosen).
    private val debuggable: Boolean
        get() = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Also repairs a device where an earlier build had switched it off.
        if (debuggable) {
            packageManager.setComponentEnabledSetting(
                iconComponent("IconDefault"),
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) applyPendingIcon()
    }

    private fun applyPendingIcon() {
        val name = pendingIcon() ?: return
        iconPrefs().edit().remove("pending").apply()
        if (name == enabledIcon()) return
        val chosen = icons[name] ?: return
        fun setState(alias: String, state: Int) = packageManager.setComponentEnabledSetting(
            iconComponent(alias), state, PackageManager.DONT_KILL_APP,
        )
        // The new one first, so there is never a moment without a launcher icon.
        setState(chosen, PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
        icons.values.filter { it != chosen && !(debuggable && it == "IconDefault") }.forEach {
            setState(it, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
        }
    }
}
