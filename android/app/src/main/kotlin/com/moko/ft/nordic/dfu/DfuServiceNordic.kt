package com.moko.ft.nordic.dfu

import android.app.Activity
import no.nordicsemi.android.dfu.DfuBaseService

class DfuServiceNordic : DfuBaseService() {
    override fun getNotificationTarget(): Class<out Activity?>? {
        // Keep null to avoid extra notification UI.
        return null
    }
}

