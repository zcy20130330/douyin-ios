package com.qinglan.chat

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.qinglan.chat.ui.QinglanRoot
import com.qinglan.chat.ui.theme.QinglanTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            QinglanTheme {
                QinglanRoot()
            }
        }
    }
}