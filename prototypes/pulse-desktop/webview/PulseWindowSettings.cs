using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;

namespace CodexCompanion.PulseWebPreview {
  internal sealed class PulseWindowSettings {
    public int Version = 1;
    public bool Pinned, HasPosition, AutoDock;
    public double Left, Top, Right, Scale = 1;
    public string Side = "right", Mode = "compact";
    // 与 macOS 对齐的持久化偏好项（兼容旧版 pulse-window.json，缺省字段保留默认值）
    public string ControlCenterTheme = "dark";
    public string FloatingSurfaceHex = "#000000";
    public bool FloatingVisible = true;
    public bool LivingMotion = true;
    public bool FloatingNetworkMonitor = true;
    public bool OpenControlCenterOnLaunch = true;
    public bool SilentLoginLaunch = true;
    public bool HotKeysEnabled = true;
    public bool CodexPaused = false;
    public int AppsPerPage = 3;
    public string FloatingVisibilityMode = "alwaysShow";
    public string FloatingDisplayMode = "primaryScreen";
    public string FocusProfile = "standard";
    public string AppLanguage = "system";
    public int OnboardingCompletedVersion = 0;
    public bool PricingAutoSync = true;
    public long PricingAutoSyncLastAttemptMs = 0;
    public string[] AppOrder;

    internal static readonly string FilePath = Path.Combine(
      Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
      "CodexQuotaOverlay",
      "pulse-window.json"
    );

    internal static PulseWindowSettings Load(string path = null) {
      path = path ?? FilePath;
      try {
        var value = File.Exists(path)
          ? new JavaScriptSerializer().Deserialize<PulseWindowSettings>(File.ReadAllText(path))
          : new PulseWindowSettings();
        if (value == null || value.Version != 1) return new PulseWindowSettings();
        if (value.Scale != 1 && value.Scale != 1.25 && value.Scale != 1.5 && value.Scale != 2) value.Scale = 1;
        if (value.Side != "left" && value.Side != "right") value.Side = "right";
        if (value.Mode != "compact" && value.Mode != "expanded" && value.Mode != "docked") value.Mode = "compact";
        if (Double.IsNaN(value.Left) || Double.IsInfinity(value.Left) || Double.IsNaN(value.Top) || Double.IsInfinity(value.Top)) value.HasPosition = false;
        value.ControlCenterTheme = NormalizeTheme(value.ControlCenterTheme);
        value.FloatingSurfaceHex = NormalizeHex(value.FloatingSurfaceHex);
        value.FloatingVisibilityMode = NormalizeVisibilityMode(value.FloatingVisibilityMode);
        value.FloatingDisplayMode = NormalizeDisplayMode(value.FloatingDisplayMode);
        value.FocusProfile = NormalizeFocusProfile(value.FocusProfile);
        value.AppLanguage = NormalizeLanguage(value.AppLanguage);
        value.AppsPerPage = ClampAppsPerPage(value.AppsPerPage);
        value.AppOrder = NormalizeAppOrder(value.AppOrder);
        return value;
      } catch {
        var fallback = new PulseWindowSettings();
        fallback.AppOrder = NormalizeAppOrder(null);
        return fallback;
      }
    }

    internal static string NormalizeTheme(string raw) {
      if (string.Equals(raw, "light", StringComparison.OrdinalIgnoreCase)) return "light";
      if (string.Equals(raw, "follow", StringComparison.OrdinalIgnoreCase)) return "follow";
      return "dark";
    }

    internal static string NormalizeVisibilityMode(string raw) {
      if (string.Equals(raw, "autoHideOnFullscreen", StringComparison.OrdinalIgnoreCase)) return "autoHideOnFullscreen";
      if (string.Equals(raw, "autoHideAlways", StringComparison.OrdinalIgnoreCase)) return "autoHideAlways";
      return "alwaysShow";
    }

    internal static string NormalizeDisplayMode(string raw) {
      if (string.Equals(raw, "followMouse", StringComparison.OrdinalIgnoreCase)) return "followMouse";
      if (string.Equals(raw, "specificScreen", StringComparison.OrdinalIgnoreCase)) return "specificScreen";
      return "primaryScreen";
    }

    internal static string NormalizeFocusProfile(string raw) {
      if (string.Equals(raw, "minimal", StringComparison.OrdinalIgnoreCase)) return "minimal";
      if (string.Equals(raw, "presentationPrivacy", StringComparison.OrdinalIgnoreCase)) return "presentationPrivacy";
      return "standard";
    }

    internal static string NormalizeLanguage(string raw) {
      if (string.Equals(raw, "zh-Hans", StringComparison.OrdinalIgnoreCase)) return "zh-Hans";
      if (string.Equals(raw, "en", StringComparison.OrdinalIgnoreCase)) return "en";
      return "system";
    }

    internal static readonly string[] ForbiddenSecretKeyFragments = new string[] {
      "token", "secret", "cookie", "password", "credential", "auth", "apikey", "api_key", "sessionkey"
    };

    internal static bool ContainsForbiddenSecretKey(object value) {
      var dict = value as Dictionary<string, object>;
      if (dict != null) {
        foreach (var pair in dict) {
          string lower = (pair.Key ?? "").ToLowerInvariant();
          for (int i = 0; i < ForbiddenSecretKeyFragments.Length; i++) {
            if (lower.IndexOf(ForbiddenSecretKeyFragments[i], StringComparison.Ordinal) >= 0) return true;
          }
          if (ContainsForbiddenSecretKey(pair.Value)) return true;
        }
        return false;
      }
      var list = value as System.Collections.IList;
      if (list != null) {
        for (int i = 0; i < list.Count; i++) {
          if (ContainsForbiddenSecretKey(list[i])) return true;
        }
      }
      return false;
    }

    internal string ExportSafeConfigJson(string appVersion) {
      var payload = new Dictionary<string, object>();
      payload["schemaVersion"] = 1;
      payload["exportedAt"] = DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture);
      payload["appVersion"] = string.IsNullOrEmpty(appVersion) ? "1.3.1" : appVersion;
      payload["controlCenterTheme"] = NormalizeTheme(ControlCenterTheme);
      payload["floatingSurfaceHex"] = NormalizeHex(FloatingSurfaceHex);
      payload["appLanguage"] = NormalizeLanguage(AppLanguage);
      payload["floatingVisible"] = FloatingVisible;
      payload["floatingAutoDock"] = AutoDock;
      payload["floatingLivingMotion"] = LivingMotion;
      payload["floatingNetworkMonitor"] = FloatingNetworkMonitor;
      payload["floatingAppsPerPage"] = ClampAppsPerPage(AppsPerPage);
      payload["floatingVisibilityMode"] = NormalizeVisibilityMode(FloatingVisibilityMode);
      payload["floatingDisplayMode"] = NormalizeDisplayMode(FloatingDisplayMode);
      payload["openControlCenterOnLaunch"] = OpenControlCenterOnLaunch;
      payload["silentLoginLaunch"] = SilentLoginLaunch;
      payload["hotKeysEnabled"] = HotKeysEnabled;
      payload["focusProfile"] = NormalizeFocusProfile(FocusProfile);
      payload["pricingAutoSync"] = PricingAutoSync;
      payload["appOrder"] = NormalizeAppOrder(AppOrder);
      return new JavaScriptSerializer().Serialize(payload);
    }

    internal bool TryApplySafeConfigJson(string jsonText, out string error) {
      error = null;
      try {
        var ser = new JavaScriptSerializer();
        var dict = ser.Deserialize<Dictionary<string, object>>(jsonText);
        if (dict == null) { error = "配置文件格式无效"; return false; }
        object v;
        if (dict.TryGetValue("controlCenterTheme", out v) && v is string) ControlCenterTheme = NormalizeTheme((string)v);
        if (dict.TryGetValue("floatingSurfaceHex", out v) && v is string) FloatingSurfaceHex = NormalizeHex((string)v);
        if (dict.TryGetValue("appLanguage", out v) && v is string) AppLanguage = NormalizeLanguage((string)v);
        if (dict.TryGetValue("floatingVisible", out v) && v is bool) FloatingVisible = (bool)v;
        if (dict.TryGetValue("floatingAutoDock", out v) && v is bool) AutoDock = (bool)v;
        if (dict.TryGetValue("floatingLivingMotion", out v) && v is bool) LivingMotion = (bool)v;
        if (dict.TryGetValue("floatingNetworkMonitor", out v) && v is bool) FloatingNetworkMonitor = (bool)v;
        if (dict.TryGetValue("floatingAppsPerPage", out v)) {
          int n;
          if (int.TryParse(Convert.ToString(v, CultureInfo.InvariantCulture), out n)) AppsPerPage = ClampAppsPerPage(n);
        }
        if (dict.TryGetValue("floatingVisibilityMode", out v) && v is string) FloatingVisibilityMode = NormalizeVisibilityMode((string)v);
        if (dict.TryGetValue("floatingDisplayMode", out v) && v is string) FloatingDisplayMode = NormalizeDisplayMode((string)v);
        if (dict.TryGetValue("openControlCenterOnLaunch", out v) && v is bool) OpenControlCenterOnLaunch = (bool)v;
        if (dict.TryGetValue("silentLoginLaunch", out v) && v is bool) SilentLoginLaunch = (bool)v;
        if (dict.TryGetValue("hotKeysEnabled", out v) && v is bool) HotKeysEnabled = (bool)v;
        if (dict.TryGetValue("focusProfile", out v) && v is string) FocusProfile = NormalizeFocusProfile((string)v);
        if (dict.TryGetValue("pricingAutoSync", out v) && v is bool) PricingAutoSync = (bool)v;
        if (dict.TryGetValue("appOrder", out v)) {
          var arr = v as System.Collections.ArrayList;
          if (arr != null) {
            var ids = new List<string>();
            for (int i = 0; i < arr.Count; i++) {
              string s = arr[i] as string;
              if (!string.IsNullOrEmpty(s)) ids.Add(s);
            }
            AppOrder = NormalizeAppOrder(ids.ToArray());
          }
        }
        return true;
      } catch (Exception ex) {
        error = ex.Message;
        return false;
      }
    }

    internal static int ClampAppsPerPage(int count) {
      if (count < 1) return 1;
      if (count > 9) return 9;
      return count;
    }

    internal static string NormalizeHex(string raw) {
      if (string.IsNullOrWhiteSpace(raw)) return "#000000";
      string cleaned = raw.Trim();
      if (cleaned.StartsWith("#", StringComparison.Ordinal)) cleaned = cleaned.Substring(1);
      if (cleaned.Length == 3) {
        cleaned = new string(new char[] { cleaned[0], cleaned[0], cleaned[1], cleaned[1], cleaned[2], cleaned[2] });
      }
      uint parsed;
      if (cleaned.Length != 6 || !uint.TryParse(cleaned, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out parsed)) {
        return "#000000";
      }
      return "#" + cleaned.ToUpperInvariant();
    }

    internal static bool IsLightSurface(string hex) {
      string norm = NormalizeHex(hex);
      uint val = uint.Parse(norm.Substring(1), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      double r = ((val >> 16) & 0xFF) / 255.0;
      double g = ((val >> 8) & 0xFF) / 255.0;
      double b = (val & 0xFF) / 255.0;
      double lr = r <= 0.03928 ? (r / 12.92) : Math.Pow((r + 0.055) / 1.055, 2.4);
      double lg = g <= 0.03928 ? (g / 12.92) : Math.Pow((g + 0.055) / 1.055, 2.4);
      double lb = b <= 0.03928 ? (b / 12.92) : Math.Pow((b + 0.055) / 1.055, 2.4);
      return (0.2126 * lr + 0.7152 * lg + 0.0722 * lb) >= 0.22;
    }

    internal static string[] NormalizeAppOrder(string[] raw) {
      List<string> list = new List<string>();
      HashSet<string> seen = new HashSet<string>(StringComparer.Ordinal);
      if (raw != null) {
        for (int i = 0; i < raw.Length; i++) {
          string id = raw[i];
          if (!string.IsNullOrEmpty(id) && Array.IndexOf(PulseApplications.Ids, id) >= 0 && seen.Add(id)) {
            list.Add(id);
          }
        }
      }
      for (int i = 0; i < PulseApplications.Ids.Length; i++) {
        string id = PulseApplications.Ids[i];
        if (seen.Add(id)) list.Add(id);
      }
      return list.ToArray();
    }

    internal bool MoveAppOrder(string id, int delta, string path = null) {
      string[] current = NormalizeAppOrder(AppOrder);
      int idx = Array.IndexOf(current, id);
      if (idx < 0) return false;
      int target = idx + delta;
      if (target < 0 || target >= current.Length || target == idx) return false;
      string[] next = (string[])current.Clone();
      string item = next[idx];
      next[idx] = next[target];
      next[target] = item;
      string[] old = AppOrder;
      AppOrder = next;
      if (Save(path)) return true;
      AppOrder = old;
      return false;
    }

    internal bool SetAutoDock(bool enabled, string path = null) {
      bool old = AutoDock; AutoDock = enabled;
      if (Save(path)) return true;
      AutoDock = old; return false;
    }

    internal bool Save(string path = null) {
      path = path ?? FilePath;
      try {
        if (AppOrder == null || AppOrder.Length == 0) AppOrder = NormalizeAppOrder(null);
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllText(path + ".tmp", new JavaScriptSerializer().Serialize(this), new UTF8Encoding(false));
        if (File.Exists(path)) File.Replace(path + ".tmp", path, null);
        else File.Move(path + ".tmp", path);
        return true;
      } catch {
        return false;
      }
    }
  }
}
