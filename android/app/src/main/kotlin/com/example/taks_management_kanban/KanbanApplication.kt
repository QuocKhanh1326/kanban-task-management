package com.example.taks_management_kanban

import android.app.Application
import io.flutter.FlutterInjector

class KanbanApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // Nạp thư viện Flutter trong khi Android chuẩn bị màn hình chính.
        FlutterInjector.instance().flutterLoader().startInitialization(this)
    }
}
