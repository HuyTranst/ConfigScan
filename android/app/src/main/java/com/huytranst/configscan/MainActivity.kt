package com.huytranst.configscan

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.Radar
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.huytranst.configscan.ui.AppColors
import com.huytranst.configscan.ui.ConfigToolScreen
import com.huytranst.configscan.ui.DdnsScreen
import com.huytranst.configscan.ui.ImouScanScreen
import com.huytranst.configscan.ui.InvoiceScreen
import com.huytranst.configscan.ui.LoginScreen
import com.huytranst.configscan.ui.MainTab
import com.huytranst.configscan.ui.MainViewModel
import com.huytranst.configscan.ui.SettingsScreen

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                val vm: MainViewModel = viewModel()
                val currentUser = vm.baoHanhUser
                if (currentUser != null && !currentUser.isExpired) {
                    ConfigScanApp(vm)
                } else {
                    LoginScreen(vm)
                }
            }
        }
    }
}

@Composable
fun ConfigScanApp(vm: MainViewModel = viewModel()) {
    Scaffold(
        bottomBar = {
            NavigationBar(containerColor = Color.White) {
                val items = listOf(
                    Triple(MainTab.CONFIG_TOOL, "ConfigTool", Icons.Default.Build),
                    Triple(MainTab.IMOU_SCAN, "Imou Scan", Icons.Default.Radar),
                    Triple(MainTab.SET_DDNS, "Set DDNS", Icons.Default.Language),
                    Triple(MainTab.INVOICE, "Hóa Đơn", Icons.Default.Description),
                    Triple(MainTab.SETTINGS, "Cài Đặt", Icons.Default.Settings)
                )
                items.forEach { (tab, label, icon) ->
                    NavigationBarItem(
                        selected = vm.selectedTab == tab,
                        onClick = { vm.selectedTab = tab },
                        icon = { Icon(icon, contentDescription = label) },
                        label = { Text(label, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = AppColors.PrimaryBlue,
                            selectedTextColor = AppColors.PrimaryBlue,
                            indicatorColor = AppColors.PrimaryBlue.copy(alpha = 0.12f)
                        )
                    )
                }
            }
        }
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (vm.selectedTab) {
                MainTab.CONFIG_TOOL -> ConfigToolScreen(vm)
                MainTab.IMOU_SCAN -> ImouScanScreen(vm)
                MainTab.SET_DDNS -> DdnsScreen(vm)
                MainTab.INVOICE -> InvoiceScreen(vm)
                MainTab.SETTINGS -> SettingsScreen(vm)
            }
        }
    }
}
