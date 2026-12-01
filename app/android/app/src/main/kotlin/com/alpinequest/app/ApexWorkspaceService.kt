package com.alpinequest.app

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Uses Apex's local SSO workspace service; tokens are never logged or stored here. */
class ApexWorkspaceService(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var connection: ServiceConnection? = null
    private var timeout: Runnable? = null

    fun bind(messenger: BinaryMessenger) {
        MethodChannel(messenger, "sabyrmap/apex_workspace").setMethodCallHandler { call, result ->
            if (call.method != "load") { result.notImplemented(); return@setMethodCallHandler }
            val request = call.argument<String>("request")
            if (request == null || request.toByteArray(Charsets.UTF_8).size > 4096) {
                result.error("invalid_request", "Не удалось сформировать запрос к Apex", null)
                return@setMethodCallHandler
            }
            if (pending != null) {
                result.error("busy", "Запрос к Apex уже выполняется", null)
                return@setMethodCallHandler
            }
            pending = result
            val reply = Messenger(Handler(Looper.getMainLooper()) { message ->
                if (message.what != 1) return@Handler false
                val response = message.data?.getString("response")
                if (response == null || response.toByteArray(Charsets.UTF_8).size > 384 * 1024) {
                    finish(null, "Некорректный ответ Apex")
                } else {
                    finish(response, null)
                }
                true
            })
            val service = object : ServiceConnection {
                override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
                    try {
                        val message = Message.obtain(null, 1)
                        message.data = Bundle().apply { putString("request", request) }
                        message.replyTo = reply
                        Messenger(binder).send(message)
                    } catch (error: Exception) { finish(null, "Не удалось запросить проекты Apex") }
                }
                override fun onServiceDisconnected(name: ComponentName?) { finish(null, "Соединение с Apex прервано") }
                override fun onBindingDied(name: ComponentName?) { finish(null, "Соединение с Apex прервано") }
                override fun onNullBinding(name: ComponentName?) { finish(null, "Сервис проектов Apex недоступен") }
            }
            connection = service
            try {
                val intent = Intent().setComponent(ComponentName("com.companyname.apex", "com.companyname.apex.LocalSsoWorkspaceService"))
                if (!activity.bindService(intent, service, Context.BIND_AUTO_CREATE)) {
                    connection = null
                    finish(null, "Сервис проектов Apex недоступен")
                    return@setMethodCallHandler
                }
                val task = Runnable { finish(null, "Превышено время ожидания Apex") }
                timeout = task
                handler.postDelayed(task, 15000)
            } catch (error: Exception) {
                connection = null
                finish(null, "Не удалось подключиться к Apex")
            }
        }
    }

    private fun finish(response: String?, error: String?) {
        val result = pending ?: return
        pending = null
        timeout?.let(handler::removeCallbacks)
        timeout = null
        connection?.let { try { activity.unbindService(it) } catch (_: IllegalArgumentException) {} }
        connection = null
        if (error != null) result.error("apex_workspace", error, null) else result.success(response)
    }

    fun dispose() { finish(null, "Запрос к Apex отменён") }
}
