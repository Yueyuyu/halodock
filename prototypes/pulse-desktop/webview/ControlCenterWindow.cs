using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Media;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;

namespace CodexCompanion.PulseWebPreview {
  internal sealed class ControlCenterWindow : Window {
    readonly WebView2 view = new WebView2();
    readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = 16 * 1024 * 1024 };
    internal event Action Ready;
    internal event Action<Dictionary<string, object>> Command;
    bool initialized, ready, allowClose, disposed;
    string pendingPayload;
    string currentTheme = "dark";

    internal ControlCenterWindow() {
      Title = "HaloDock · 控制中心";
      Width = 1000;
      Height = 680;
      MinWidth = 760;
      MinHeight = 540;
      WindowStartupLocation = WindowStartupLocation.CenterScreen;
      Background = new SolidColorBrush(Color.FromRgb(11, 13, 17));
      ShowInTaskbar = true;
      Content = view;
      Loaded += async delegate { await InitializeAsync(); };
      Closing += OnClosing;
      Closed += delegate { disposed = true; view.Dispose(); };
    }

    async Task InitializeAsync() {
      if (initialized || disposed) return;
      initialized = true;
      try {
        var profile = Path.Combine(
          Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
          "CodexCompanionPulsePreview",
          PulseDistribution.PublicBrand ? "WebView2-Public" : "WebView2"
        );
        var env = await CoreWebView2Environment.CreateAsync(null, profile, null);
        if (disposed) return;
        await view.EnsureCoreWebView2Async(env);
        var core = view.CoreWebView2;
        core.Settings.AreDevToolsEnabled = false;
        core.Settings.AreDefaultContextMenusEnabled = false;
        core.Settings.IsStatusBarEnabled = false;
        core.Settings.IsZoomControlEnabled = false;
        core.Settings.AreBrowserAcceleratorKeysEnabled = false;
        core.NavigationStarting += delegate(object sender, CoreWebView2NavigationStartingEventArgs e) {
          if (!String.Equals(e.Uri, "about:blank", StringComparison.OrdinalIgnoreCase) &&
              !e.Uri.StartsWith("data:", StringComparison.OrdinalIgnoreCase)) {
            e.Cancel = true;
          }
        };
        core.NewWindowRequested += delegate(object sender, CoreWebView2NewWindowRequestedEventArgs e) { e.Handled = true; };
        core.PermissionRequested += delegate(object sender, CoreWebView2PermissionRequestedEventArgs e) { e.State = CoreWebView2PermissionState.Deny; };
        core.DownloadStarting += delegate(object sender, CoreWebView2DownloadStartingEventArgs e) { e.Cancel = true; };
        core.WebMessageReceived += OnWebMessage;
        view.DefaultBackgroundColor = System.Drawing.Color.FromArgb(255, 11, 13, 17);
        core.NavigateToString(ControlCenterHtml.Document);
      } catch {
      }
    }

    void OnWebMessage(object sender, CoreWebView2WebMessageReceivedEventArgs e) {
      try {
        var message = json.Deserialize<Dictionary<string, object>>(e.WebMessageAsJson);
        if (message == null || !message.ContainsKey("type")) return;
        var type = Convert.ToString(message["type"]);
        if (type == "ready") {
          ready = true;
          if (pendingPayload != null && view.CoreWebView2 != null) {
            view.CoreWebView2.PostWebMessageAsJson(pendingPayload);
            pendingPayload = null;
          }
          if (Ready != null) Ready();
          return;
        }
        if (Command != null) Command(message);
      } catch {
      }
    }

    internal void ApplyTheme(string theme, string floatingHex = null) {
      string mode = PulseWindowSettings.NormalizeTheme(theme);
      string hex = PulseWindowSettings.NormalizeHex(floatingHex);
      string effectiveKey = mode + ":" + hex;
      if (effectiveKey == currentTheme) return;
      currentTheme = effectiveKey;
      if (disposed) return;
      bool isLight = mode == "light" || (mode == "follow" && PulseWindowSettings.IsLightSurface(hex));
      if (mode == "follow" && hex != "#000000" && hex != "#F8FAFC" && hex != "#FFFFFF") {
        uint val = uint.Parse(hex.Substring(1), System.Globalization.NumberStyles.HexNumber, System.Globalization.CultureInfo.InvariantCulture);
        byte r = (byte)((val >> 16) & 0xFF);
        byte g = (byte)((val >> 8) & 0xFF);
        byte b = (byte)(val & 0xFF);
        Background = new SolidColorBrush(Color.FromRgb(r, g, b));
        view.DefaultBackgroundColor = System.Drawing.Color.FromArgb(255, r, g, b);
      } else if (isLight) {
        Background = new SolidColorBrush(Color.FromRgb(244, 246, 249));
        view.DefaultBackgroundColor = System.Drawing.Color.FromArgb(255, 244, 246, 249);
      } else {
        Background = new SolidColorBrush(Color.FromRgb(11, 13, 17));
        view.DefaultBackgroundColor = System.Drawing.Color.FromArgb(255, 11, 13, 17);
      }
    }

    internal void PushState(object payload) {
      if (disposed) return;
      var serialized = json.Serialize(new { type = "state", payload = payload });
      if (!ready || view.CoreWebView2 == null) {
        pendingPayload = serialized;
        return;
      }
      try {
        view.CoreWebView2.PostWebMessageAsJson(serialized);
      } catch {
      }
    }

    internal void NavigateToUsage(string appId) {
      if (disposed) return;
      ShowAndActivate();
      if (ready && view.CoreWebView2 != null) {
        try {
          view.CoreWebView2.PostWebMessageAsJson(json.Serialize(new { type = "navigate", section = "usage", appId = appId }));
        } catch {
        }
      }
    }

    internal void ShowAndActivate() {
      if (disposed) return;
      if (!IsVisible) Show();
      if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
      Activate();
      Topmost = true;
      Topmost = false;
      Focus();
    }

    internal void ForceClose() {
      allowClose = true;
      if (!disposed) Close();
    }

    void OnClosing(object sender, CancelEventArgs e) {
      if (!allowClose) {
        e.Cancel = true;
        Hide();
      }
    }
  }
}
