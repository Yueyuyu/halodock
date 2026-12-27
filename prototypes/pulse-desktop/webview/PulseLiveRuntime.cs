using System;
using System.Collections.Generic;
using System.IO;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using CodexQuotaOverlay;
using Forms=System.Windows.Forms;

namespace CodexCompanion.PulseWebPreview {
  internal sealed class PulseLiveRuntime : IDisposable {
    readonly WidgetWindow widget;
    readonly DispatcherTimer timer;
    readonly TaskLightNotifier notifier;
    readonly Forms.NotifyIcon tray;
    readonly PulseTrayIcon trayArtwork;
    readonly PulseWindowSettings preferences;
    readonly Forms.ToolStripMenuItem autoDock;
    readonly bool verification;
    readonly bool background;
    readonly PulseAppearanceSettings appearance;
    readonly PulseAccountService accounts;
    internal readonly PulseLiveModel Model;
    readonly EventWaitHandle reopenSignal;
    readonly RegisteredWaitHandle reopenWait;
    readonly PulseNetworkMonitor networkMonitor;
    readonly UsageBillingEngine usageBilling;
    ControlCenterWindow controlCenter;
    AppServerClient client;
    HashSet<string> openApplications=new HashSet<string>();
    DateTime connectedAt,lastQuotaRequest,lastUsageRefresh;
    bool usageScanning;
    object cachedUsageDto;
    bool disposed,ready;
    bool autoHiddenByFullscreen;
    string updateState="idle",updateMessage="",updateLatestVersion="",updateReleaseUrl="https://github.com/Yueyuyu/halodock/releases";
    string pricingSyncState="idle",pricingSyncMessage="";
    bool pricingSyncInProgress;
    string configTransferNotice="";
    HwndSource hotKeySource;
    IntPtr hotKeyHwnd=IntPtr.Zero;
    const int WM_HOTKEY=0x0312;
    const uint MOD_ALT=0x0001;
    const int HK_CONTROL_CENTER=9101,HK_FLOATING=9102,HK_ATTENTION=9103;
    [StructLayout(LayoutKind.Sequential)] struct WIN_RECT { public int Left,Top,Right,Bottom; }
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd,int id,uint fsModifiers,uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd,int id);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd,out WIN_RECT rect);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd,out uint pid);
    internal int TaskUpdates {get;private set;}
    internal bool ShouldOpenControlCenterOnLaunch {get {return preferences.OpenControlCenterOnLaunch&&!(background&&preferences.SilentLoginLaunch);}}

    internal PulseLiveRuntime(WidgetWindow window,bool verify=false,bool runInBackground=false) {
      widget=window;verification=verify;
      background=runInBackground;
      appearance=PulseAppearanceSettings.ForBuild(PulseAppearanceSettings.FilePath,verify);
      accounts=new PulseAccountService(!verify,requireConsent:PulseDistribution.PublicBrand);accounts.Changed+=OnAccountsChanged;
      Model=new PulseLiveModel(verify?TaskLightSettings.CreateTransient():TaskLightSettings.Load());
      preferences=verify?new PulseWindowSettings():PulseWindowSettings.Load();
      preferences.AppOrder=PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder);
      networkMonitor=verify?null:new PulseNetworkMonitor();
      if(networkMonitor!=null) {
        networkMonitor.Updated+=delegate {
          if(!disposed)widget.Dispatcher.BeginInvoke(new Action(Publish));
        };
      }
      usageBilling=verify?null:new UsageBillingEngine();
      notifier=new TaskLightNotifier(verify?(Action<TaskToastKind,TaskSnapshot>)delegate {}:null);
      notifier.TaskActivated+=delegate(object sender,TaskActivatedEventArgs e){OpenTask(e.Task);};
      widget.Title="HaloDock · 应用状态";widget.Topmost=Model.AlwaysOnTop;
      widget.Ready+=Start;
      widget.Command+=Command;
      widget.PlacementChanged+=SavePlacement;
      widget.Failed+=delegate {Model.Disconnect();Model.Notice="桌面呈现连接异常，请从托盘刷新或重新启动";};
      tray=new Forms.NotifyIcon {Text="HaloDock · 应用状态"};
      trayArtwork=new PulseTrayIcon(tray,widget.Dispatcher,!verify);
      tray.Visible=!verify;
      var menu=new Forms.ContextMenuStrip();
      menu.Items.Add("打开 HaloDock 控制中心",null,delegate {OpenControlCenter();});
      menu.Items.Add("多 AI 额度与账单",null,delegate {OpenUsageBilling(null);});
      menu.Items.Add("展开桌面浮条",null,delegate {ShowFromTray();});
      menu.Items.Add("立即刷新",null,delegate {Refresh();});
      menu.Items.Add("贴边收起",null,delegate {widget.Send("mode","docked");});
      autoDock=new Forms.ToolStripMenuItem("自动贴边") {Checked=preferences.AutoDock,CheckOnClick=true};
      autoDock.Click+=delegate {SetAutoDock(autoDock.Checked);};menu.Items.Add(autoDock);
      if(!PulseDistribution.PublicBrand) {
        var icons=new Forms.ToolStripMenuItem("Codex 图标");
        icons.DropDownItems.Add("品牌图标",null,delegate {SetIcon("codex","brand");});
        icons.DropDownItems.Add("机器人",null,delegate {SetIcon("codex","robot");});menu.Items.Add(icons);
      }
      var topmost=new Forms.ToolStripMenuItem("始终置顶") {Checked=Model.AlwaysOnTop,CheckOnClick=true};
      topmost.Click+=delegate {if(Model.SetAlwaysOnTop(topmost.Checked))widget.Topmost=topmost.Checked;else topmost.Checked=Model.AlwaysOnTop;Publish();};menu.Items.Add(topmost);
      menu.Items.Add("退出并暂停自动恢复",null,delegate {
        if(!verification&&!PulseBackgroundPause.TryPause(PulseBackgroundPause.FilePath)) {
          Model.Notice="无法保存暂停状态，未退出；请检查本机设置目录";Publish();return;
        }
        Application.Current.Shutdown();
      });tray.ContextMenuStrip=menu;
      tray.DoubleClick+=delegate {OpenControlCenter();};
      if(!verify) {
        try {
          reopenSignal=new EventWaitHandle(false,EventResetMode.AutoReset,"Local\\CodexQuotaOverlay.OpenControlCenter");
          reopenWait=ThreadPool.RegisterWaitForSingleObject(reopenSignal,delegate {
            if(!disposed)widget.Dispatcher.BeginInvoke(new Action(OpenControlCenter));
          },null,-1,false);
        } catch { }
      }
      timer=new DispatcherTimer {Interval=TimeSpan.FromSeconds(2)};timer.Tick+=Tick;
    }

    void OnAccountsChanged() {
      RecordQuotaHistoryAsync();
      Publish();
    }

    void Start() {
      if(ready)return;ready=true;
      if(preferences.HasPosition)widget.RestorePosition(preferences.Side=="right"?preferences.Right-widget.Width:preferences.Left,preferences.Top);
      widget.Send("side",preferences.Side);widget.Send("scale",preferences.Scale);
      widget.Send("pinned",preferences.Pinned);widget.Send("mode",preferences.Mode);
      widget.AutoDock=preferences.AutoDock;widget.Send("auto-dock",preferences.AutoDock);
      widget.Send("apps-per-page",preferences.AppsPerPage);
      widget.Send("living-motion",preferences.LivingMotion);
      widget.Send("surface-hex",preferences.FloatingSurfaceHex);
      widget.Send("network-monitor",preferences.FloatingNetworkMonitor);
      if(networkMonitor!=null&&preferences.FloatingNetworkMonitor)networkMonitor.SetEnabled(true);
      RefreshUsageBillingAsync(true);
      timer.Start();Tick(null,EventArgs.Empty);
    }

    void Dispatch(object sender,Action action) {
      if(disposed||sender!=client)return;
      widget.Dispatcher.BeginInvoke(new Action(delegate {if(!disposed&&sender==client) {action();Publish();}}));
    }

    void Connect() {
      var next=new AppServerClient();client=next;connectedAt=DateTime.UtcNow;lastQuotaRequest=connectedAt;
      next.QuotaUpdated+=delegate(object sender,QuotaEventArgs e) {Dispatch(sender,delegate {Model.ApplyQuota(e.Snapshot);RecordQuotaHistoryAsync();});};
      next.QuotaConnectionChanged+=delegate(object sender,TaskConnectionEventArgs e) {if(!e.Connected)Dispatch(sender,()=>Model.QuotaState="error");};
      next.TasksUpdated+=delegate(object sender,TaskListEventArgs e) {Dispatch(sender,delegate {Model.ApplyTasks(e.Snapshot);TaskUpdates++;if(!PresentationPrivacy)notifier.Update(e.Snapshot);});};
      next.TaskConnectionChanged+=delegate(object sender,TaskConnectionEventArgs e) {if(!e.Connected)Dispatch(sender,delegate {Model.TasksState="error";notifier.Reset();});};
      next.Start();
    }

    void Tick(object sender,EventArgs e) {
      if(disposed||!ready)return;
      openApplications=new HashSet<string>(verification?(CodexWindowTracker.IsCodexDesktopRunning()?new[]{"codex"}:new string[0]):PulseApplicationPresence.Read());
      accounts.SetOpenApplications(openApplications);
      bool running=openApplications.Contains("codex");
      ApplyPresence(openApplications.Count>0);
      accounts.Tick();
      if(!verification&&(DateTime.UtcNow-lastUsageRefresh)>TimeSpan.FromSeconds(45)) {
        RefreshUsageBillingAsync(false);
      }
      if(preferences.CodexPaused) {
        if(client!=null)StopClient();
        Model.QuotaState="unavailable";Model.TasksState="unavailable";
        Publish();return;
      }
      if(!running) {StopClient();Model.Disconnect();Publish();return;}
      if(client==null) {
        Model.QuotaState=Model.TasksState="loading";
        try {Connect();}catch {StopClient();Model.Disconnect();}
        Publish();return;
      }
      var now=DateTime.UtcNow;
      if(now-(Model.TasksAt>connectedAt?Model.TasksAt:connectedAt)>TimeSpan.FromSeconds(30)) {
        StopClient();Model.Disconnect();Publish();return;
      }
      if(now-(Model.TasksAt>connectedAt?Model.TasksAt:connectedAt)>TimeSpan.FromSeconds(12)) {Model.TasksState="error";notifier.Reset();}
      if(now-(Model.QuotaAt>connectedAt?Model.QuotaAt:connectedAt)>TimeSpan.FromMinutes(2))Model.QuotaState="error";
      // 异步读取与请求合并由现有客户端负责；UI 线程不等待账户 RPC。
      try {
        client.RequestTaskRefresh();
        if(now-lastQuotaRequest>TimeSpan.FromSeconds(60)) {lastQuotaRequest=now;client.RequestRefresh();}
      } catch {StopClient();Model.Disconnect();}
      Publish();
    }

    void Refresh() {
      Model.Notice="";
      if(preferences.CodexPaused) {
        Publish();return;
      }
      try {if(client==null)Tick(null,EventArgs.Empty);else {lastQuotaRequest=DateTime.UtcNow;client.RequestRefresh();client.RequestTaskRefresh();}}
      catch {StopClient();Model.Disconnect();Model.Notice="连接已中断，正在重试";}
      RefreshUsageBillingAsync(true);
      if(networkMonitor!=null&&preferences.FloatingNetworkMonitor)networkMonitor.ProbeNow();
      Publish();
    }

    void RefreshUsageBillingAsync(bool force) {
      if(disposed||verification||usageBilling==null)return;
      if(usageScanning&&!force)return;
      usageScanning=true;
      lastUsageRefresh=DateTime.UtcNow;
      var liveMap=CollectLiveQuotaMap();
      var order=PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder);
      Task.Run(delegate {
        object built=null;
        try {
          usageBilling.RecordQuotaSnapshots(liveMap);
          usageBilling.ScanLocalLogsNow();
          built=usageBilling.BuildControlCenterDto(liveMap,order);
        } catch { }
        widget.Dispatcher.BeginInvoke(new Action(delegate {
          usageScanning=false;
          if(built!=null)cachedUsageDto=built;
          if(!disposed) {
            MaybeAutoSyncPricingCatalog();
            Publish();
          }
        }));
      });
    }

    void MaybeAutoSyncPricingCatalog() {
      if(disposed||verification||usageBilling==null||!preferences.PricingAutoSync||pricingSyncInProgress)return;
      if(!usageBilling.HasUncataloguedModels())return;
      long nowMs=(long)Math.Round((DateTimeOffset.UtcNow-new DateTimeOffset(1970,1,1,0,0,0,TimeSpan.Zero)).TotalMilliseconds);
      if(preferences.PricingAutoSyncLastAttemptMs>0&&(nowMs-preferences.PricingAutoSyncLastAttemptMs)<86400000L)return;
      preferences.PricingAutoSyncLastAttemptMs=nowMs;
      preferences.Save();
      SyncPublicPricingCatalogAsync(false);
    }

    void SyncPublicPricingCatalogAsync(bool manual) {
      if(disposed||verification||usageBilling==null||pricingSyncInProgress)return;
      pricingSyncInProgress=true;
      pricingSyncState="syncing";
      pricingSyncMessage="正在同步公开价目…";
      Publish();
      var liveMap=CollectLiveQuotaMap();
      var order=PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder);
      Task.Run(delegate {
        string msg="";
        int count=0;
        string[] sources=new string[0];
        bool ok=false;
        object rebuilt=null;
        try {
          ok=usageBilling.SyncPublicPricingCatalog(out msg,out count,out sources);
          if(ok)rebuilt=usageBilling.BuildControlCenterDto(liveMap,order);
        } catch(Exception ex) {
          ok=false;
          msg=ex.Message;
        }
        widget.Dispatcher.BeginInvoke(new Action(delegate {
          pricingSyncInProgress=false;
          pricingSyncState=ok?"synced":"failed";
          pricingSyncMessage=msg??"";
          if(rebuilt!=null)cachedUsageDto=rebuilt;
          if(!disposed)Publish();
        }));
      });
    }

    void RecordQuotaHistoryAsync() {
      if(disposed||verification||usageBilling==null)return;
      var liveMap=CollectLiveQuotaMap();
      Task.Run(delegate {
        try { usageBilling.RecordQuotaSnapshots(liveMap); } catch { }
      });
    }

    Dictionary<string,UsageLiveQuotaInfo> CollectLiveQuotaMap() {
      var map=new Dictionary<string,UsageLiveQuotaInfo>(StringComparer.OrdinalIgnoreCase);
      var codexSnap=Model.Snapshot();
      var codexInfo=new UsageLiveQuotaInfo {
        AppId="codex",
        IsOpen=openApplications.Contains("codex"),
        QuotaState=codexSnap.quotaState,
        SourceLabel=preferences.CodexPaused?"已暂停":"Codex 只读",
        Notice=codexSnap.notice,
        Windows=ParseWindowsFromObjects(codexSnap.quotaWindows)
      };
      map["codex"]=codexInfo;

      if(!verification) {
        var ser=new JavaScriptSerializer();
        foreach(var item in accounts.Snapshots(appearance)) {
          try {
            var dict=ser.Deserialize<Dictionary<string,object>>(ser.Serialize(item));
            object idObj,stObj;
            if(dict!=null&&dict.TryGetValue("id",out idObj)&&idObj is string&&dict.TryGetValue("state",out stObj)) {
              var st=stObj as Dictionary<string,object>;
              if(st==null)continue;
              string aid=(string)idObj;
              object winsObj;
              object[] winArr=st.TryGetValue("quotaWindows",out winsObj)?(winsObj as object[]):null;
              map[aid]=new UsageLiveQuotaInfo {
                AppId=aid,
                IsOpen=openApplications.Contains(aid),
                QuotaState=GetStr(st,"quotaState"),
                SourceLabel=GetStr(st,"quotaSource"),
                Notice=GetStr(st,"notice"),
                Windows=ParseWindowsFromObjects(winArr)
              };
            }
          } catch { }
        }
      }
      return map;
    }

    static List<UsageLiveWindowInfo> ParseWindowsFromObjects(object[] rawWindows) {
      var list=new List<UsageLiveWindowInfo>();
      if(rawWindows==null)return list;
      var ser=new JavaScriptSerializer();
      for(int i=0;i<rawWindows.Length;i++) {
        try {
          Dictionary<string,object> d=rawWindows[i] as Dictionary<string,object>;
          if(d==null&&rawWindows[i]!=null)d=ser.Deserialize<Dictionary<string,object>>(ser.Serialize(rawWindows[i]));
          if(d==null)continue;
          string label=GetStr(d,"label")??"剩余额度";
          string shortTag=GetStr(d,"shortTag")??"";
          string grp=GetStr(d,"group");
          double rem=GetDouble(d,"remaining")??0;
          string resetsAt=GetStr(d,"resetsAt");
          long? resetMs=null;
          DateTimeOffset dto;
          if(!string.IsNullOrEmpty(resetsAt)&&DateTimeOffset.TryParse(resetsAt,CultureInfo.InvariantCulture,DateTimeStyles.AssumeUniversal,out dto)) {
            resetMs=(long)Math.Round((dto.ToUniversalTime()-new DateTimeOffset(1970,1,1,0,0,0,TimeSpan.Zero)).TotalMilliseconds);
          }
          list.Add(new UsageLiveWindowInfo {
            Id=GetStr(d,"id")??("w-"+i.ToString(CultureInfo.InvariantCulture)+"-"+label),
            Label=label,
            ShortTag=shortTag,
            Group=grp,
            Remaining=(int)Math.Round(rem),
            RemainingPercent=Math.Max(0.0,Math.Min(100.0,rem)),
            ResetsAtMs=resetMs
          });
        } catch { }
      }
      return list;
    }

    static string GetStr(Dictionary<string,object> d,string key) {
      object v;return (d!=null&&d.TryGetValue(key,out v))?(v as string):null;
    }

    static double? GetDouble(Dictionary<string,object> d,string key) {
      object v;
      if(d==null||!d.TryGetValue(key,out v)||v==null||v is bool)return null;
      try {
        double num=Convert.ToDouble(v,CultureInfo.InvariantCulture);
        return (double.IsNaN(num)||double.IsInfinity(num))?(double?)null:(double?)num;
      } catch { return null; }
    }

    void Command(Dictionary<string,object> message) {
      if(disposed)return;
      var type=Convert.ToString(message["type"]);
      if(type=="auto-dock") {object value;if(message.TryGetValue("value",out value)&&value is bool)SetAutoDock((bool)value);return;}
      if(type=="open-control-center") {OpenControlCenter();return;}
      if(type=="open-usage") {object appIdObj;OpenUsageBilling(message.TryGetValue("applicationId",out appIdObj)?(appIdObj as string):null);return;}
      if(type!="pin") {
        object appId;if(!message.TryGetValue("applicationId",out appId)||!(appId is string)||!PulseBackgroundPolicy.AcceptsApplication((string)appId))return;
        if(!openApplications.Contains((string)appId))return;
      }
      if(type!="pin"&&(string)message["applicationId"]!="codex") {
        string applicationId=(string)message["applicationId"];
        if(type=="icon-mode") {object value;if(message.TryGetValue("value",out value)&&value is string)SetIcon(applicationId,(string)value);}
        else accounts.Command(applicationId,type);
        return;
      }
      if(type=="refresh")Refresh();
      else if(type=="watch") {
        object id,value;if(message.TryGetValue("id",out id)&&id is string&&message.TryGetValue("watched",out value)&&value is bool)Model.SetWatch((string)id,(bool)value);
        Publish();
      } else if(type=="open-task") {
        object id;if(message.TryGetValue("id",out id)&&id is string)OpenTask(Model.FindTask((string)id));
      } else if(type=="icon-mode") {
        object value;if(message.TryGetValue("value",out value)&&value is string)SetIcon((string)message["applicationId"],(string)value);
      } else if(type=="pin") {
        object value;if(!message.TryGetValue("value",out value)||!(value is bool))return;
        bool old=preferences.Pinned;preferences.Pinned=(bool)value;
        if(!verification&&!preferences.Save()) {preferences.Pinned=old;Model.Notice="固定状态保存失败，请重试";}
        widget.Send("pinned",preferences.Pinned);Publish();
      }
    }

    void OpenTask(TaskSnapshot task) {
      if(verification)return;
      if(task==null) {Model.Notice="任务已不在当前列表中，请刷新后重试";Publish();return;}
      string status;
      if(!CodexThreadNavigator.TryOpen(task,out status)) {Model.Notice=status;if(!PresentationPrivacy)notifier.ShowNavigationError(task,status);}
      else Model.Notice="已请求 Codex 打开对应任务";
      Publish();
    }

    void SavePlacement() {
      if(!ready||disposed||verification)return;
      preferences.HasPosition=true;preferences.Left=widget.Left;preferences.Top=widget.Top;preferences.Right=widget.Left+widget.Width;
      preferences.Mode=widget.Mode;preferences.Side=widget.Side;preferences.Scale=widget.RenderScale;
      if(!preferences.Save()) {Model.Notice="窗口位置保存失败";Publish();}
    }

    void SetAutoDock(bool enabled) {
      string notice="";
      if(verification)preferences.AutoDock=enabled;
      else notice=preferences.SetAutoDock(enabled)?"":"自动贴边保存失败，已保留原设置";
      autoDock.Checked=preferences.AutoDock;widget.AutoDock=preferences.AutoDock;
      widget.Send("auto-dock",preferences.AutoDock);widget.Send("window-notice",notice);Publish();
    }

    void ShowFromTray() {
      preferences.FloatingVisible=true;
      if(!verification)preferences.Save();
      Tick(null,EventArgs.Empty);
      if(openApplications.Count>0){widget.Show();widget.Send("mode","expanded");}
      else tray.ShowBalloonTip(3000,"HaloDock 后台运行中","打开已登记的 AI 应用后会自动显示桌面浮条。",Forms.ToolTipIcon.Info);
      Publish();
    }

    internal void OpenControlCenter() {
      if(disposed||verification)return;
      EnsureControlCenter();
      controlCenter.ApplyTheme(preferences.ControlCenterTheme,preferences.FloatingSurfaceHex);
      controlCenter.ShowAndActivate();
      RefreshUsageBillingAsync(false);
      Publish();
    }

    internal void OpenUsageBilling(string appId) {
      if(disposed||verification)return;
      EnsureControlCenter();
      controlCenter.ApplyTheme(preferences.ControlCenterTheme,preferences.FloatingSurfaceHex);
      controlCenter.NavigateToUsage(appId);
      RefreshUsageBillingAsync(false);
      Publish();
    }

    void EnsureControlCenter() {
      if(controlCenter!=null)return;
      controlCenter=new ControlCenterWindow();
      controlCenter.ApplyTheme(preferences.ControlCenterTheme,preferences.FloatingSurfaceHex);
      controlCenter.Ready+=delegate {
        Publish();
        RefreshUsageBillingAsync(false);
        if(networkMonitor!=null&&preferences.FloatingNetworkMonitor)networkMonitor.ProbeNow();
      };
      controlCenter.Command+=OnControlCenterCommand;
    }

    void OnControlCenterCommand(Dictionary<string,object> message) {
      if(disposed||message==null||!message.ContainsKey("type"))return;
      var type=Convert.ToString(message["type"]);
      if(type=="show-widget") {ShowFromTray();return;}
      if(type=="dock-widget") {widget.Send("mode","docked");Publish();return;}
      if(type=="probe-network") {if(networkMonitor!=null)networkMonitor.ProbeNow();return;}
      if(type=="open-network-history") {if(networkMonitor!=null)networkMonitor.OpenHistoryFolder();return;}
      if(type=="offline-network-reset") {
        if(networkMonitor!=null)networkMonitor.TriggerOfflineReset(delegate { if(!disposed)widget.Dispatcher.BeginInvoke(new Action(Publish)); });
        return;
      }
      if(type=="refresh-usage") {RefreshUsageBillingAsync(true);return;}
      if(type=="set-theme") {
        string next=PulseWindowSettings.NormalizeTheme(GetStr(message,"value"));
        preferences.ControlCenterTheme=next;
        if(!verification)preferences.Save();
        if(controlCenter!=null)controlCenter.ApplyTheme(next,preferences.FloatingSurfaceHex);
        Publish();return;
      }
      if(type=="set-surface-hex") {
        string hex=PulseWindowSettings.NormalizeHex(GetStr(message,"value"));
        preferences.FloatingSurfaceHex=hex;
        if(!verification)preferences.Save();
        widget.Send("surface-hex",hex);
        if(controlCenter!=null)controlCenter.ApplyTheme(preferences.ControlCenterTheme,hex);
        Publish();return;
      }
      if(type=="reset-surface-color") {
        preferences.FloatingSurfaceHex="#000000";
        if(!verification)preferences.Save();
        widget.Send("surface-hex","#000000");
        if(controlCenter!=null)controlCenter.ApplyTheme(preferences.ControlCenterTheme,"#000000");
        Publish();return;
      }
      if(type=="toggle-floating-visible") {
        object val;bool next=(message.TryGetValue("value",out val)&&val is bool)?(bool)val:!preferences.FloatingVisible;
        preferences.FloatingVisible=next;
        if(!verification)preferences.Save();
        ApplyPresence(openApplications.Count>0);
        Publish();return;
      }
      if(type=="toggle-living-motion") {
        object val;bool next=(message.TryGetValue("value",out val)&&val is bool)?(bool)val:!preferences.LivingMotion;
        preferences.LivingMotion=next;
        if(!verification)preferences.Save();
        widget.Send("living-motion",next);
        Publish();return;
      }
      if(type=="toggle-network-monitor") {
        object val;bool next=(message.TryGetValue("value",out val)&&val is bool)?(bool)val:!preferences.FloatingNetworkMonitor;
        preferences.FloatingNetworkMonitor=next;
        if(!verification)preferences.Save();
        if(networkMonitor!=null)networkMonitor.SetEnabled(next);
        widget.Send("network-monitor",next);
        Publish();return;
      }
      if(type=="set-apps-per-page") {
        double? num=GetDouble(message,"value");
        if(num.HasValue) {
          preferences.AppsPerPage=PulseWindowSettings.ClampAppsPerPage((int)Math.Round(num.Value));
          if(!verification)preferences.Save();
          widget.Send("apps-per-page",preferences.AppsPerPage);
          Publish();
        }
        return;
      }
      if(type=="set-scale") {
        double? num=GetDouble(message,"value");
        if(num.HasValue) {
          double s=num.Value;
          if(s!=1&&s!=1.25&&s!=1.5&&s!=2)s=1;
          preferences.Scale=s;
          if(!verification)preferences.Save();
          widget.Send("scale",s);
          Publish();
        }
        return;
      }
      if(type=="move-app-order") {
        string aid=GetStr(message,"applicationId");
        double? delta=GetDouble(message,"delta");
        if(!string.IsNullOrEmpty(aid)&&delta.HasValue) {
          int step=(int)Math.Round(delta.Value);
          if(step==-1||step==1) {
            preferences.MoveAppOrder(aid,step);
            Publish();
          }
        }
        return;
      }
      if(type=="reset-floating-position") {
        preferences.HasPosition=false;
        preferences.Side="right";
        preferences.FloatingVisible=true;
        if(!verification)preferences.Save();
        widget.Send("side","right");
        widget.RestorePosition(SystemParameters.WorkArea.Right-widget.Width-24,SystemParameters.WorkArea.Top+100);
        ApplyPresence(openApplications.Count>0);
        Publish();return;
      }
      if(type=="toggle-open-on-launch") {
        object val;bool next=(message.TryGetValue("value",out val)&&val is bool)?(bool)val:!preferences.OpenControlCenterOnLaunch;
        preferences.OpenControlCenterOnLaunch=next;
        if(!verification)preferences.Save();
        Publish();return;
      }
      if(type=="toggle-silent-login") {
        object val;bool next=(message.TryGetValue("value",out val)&&val is bool)?(bool)val:!preferences.SilentLoginLaunch;
        preferences.SilentLoginLaunch=next;
        if(!verification)preferences.Save();
        Publish();return;
      }
      if(type=="toggle-hotkeys") {
        object val;bool next=(message.TryGetValue("value",out val)&&val is bool)?(bool)val:!preferences.HotKeysEnabled;
        preferences.HotKeysEnabled=next;
        if(!verification)preferences.Save();
        SyncWin32HotKeys();
        Publish();return;
      }
      if(type=="set-visibility-mode") {
        preferences.FloatingVisibilityMode=PulseWindowSettings.NormalizeVisibilityMode(GetStr(message,"value"));
        if(!verification)preferences.Save();
        autoHiddenByFullscreen=false;
        ApplyPresence(openApplications.Count>0);
        Publish();return;
      }
      if(type=="set-display-mode") {
        preferences.FloatingDisplayMode=PulseWindowSettings.NormalizeDisplayMode(GetStr(message,"value"));
        if(!verification)preferences.Save();
        Publish();return;
      }
      if(type=="set-focus-profile") {
        preferences.FocusProfile=PulseWindowSettings.NormalizeFocusProfile(GetStr(message,"value"));
        if(!verification)preferences.Save();
        Publish();return;
      }
      if(type=="set-language") {
        preferences.AppLanguage=PulseWindowSettings.NormalizeLanguage(GetStr(message,"value"));
        if(!verification)preferences.Save();
        Publish();return;
      }
      if(type=="export-config") {
        ExportConfigWithDialog();
        Publish();return;
      }
      if(type=="import-config") {
        ImportConfigWithDialog();
        Publish();return;
      }
      if(type=="check-updates") {
        CheckGitHubUpdatesAsync();
        Publish();return;
      }
      if(type=="open-release-page") {
        try { Process.Start(new ProcessStartInfo(updateReleaseUrl) { UseShellExecute=true }); } catch { }
        return;
      }
      if(type=="toggle-codex-pause") {
        preferences.CodexPaused=!preferences.CodexPaused;
        if(!verification)preferences.Save();
        if(preferences.CodexPaused) { StopClient(); Model.Disconnect(); Model.Notice="已暂停 Codex 只读轮询"; }
        else { Model.Notice=""; Tick(null,EventArgs.Empty); }
        Publish();return;
      }
      if(type=="update-price-rule"||type=="add-price-rule") {
        if(usageBilling!=null) {
          string id=GetStr(message,"id");
          if(!string.IsNullOrWhiteSpace(id)) {
            usageBilling.UpsertPriceRule(new UsagePriceRule {
              id=id,
              displayName=GetStr(message,"displayName")??id,
              provider=GetStr(message,"provider")??"自定义",
              inputPerMillion=GetDouble(message,"inputPerMillion")??2.0,
              cachedInputPerMillion=GetDouble(message,"cachedInputPerMillion")??0.2,
              cacheWritePerMillion=GetDouble(message,"cacheWritePerMillion")??0.0,
              outputPerMillion=GetDouble(message,"outputPerMillion")??10.0,
              isCustom=type=="add-price-rule"
            });
            cachedUsageDto=usageBilling.BuildControlCenterDto(CollectLiveQuotaMap(),PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder));
            Publish();
          }
        }
        return;
      }
      if(type=="delete-price-rule") {
        if(usageBilling!=null) {
          usageBilling.DeleteCustomPriceRule(GetStr(message,"id"));
          cachedUsageDto=usageBilling.BuildControlCenterDto(CollectLiveQuotaMap(),PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder));
          Publish();
        }
        return;
      }
      if(type=="revert-price-rule") {
        if(usageBilling!=null) {
          usageBilling.RevertUserOverride(GetStr(message,"id"));
          cachedUsageDto=usageBilling.BuildControlCenterDto(CollectLiveQuotaMap(),PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder));
          Publish();
        }
        return;
      }
      if(type=="sync-pricing-catalog") {
        SyncPublicPricingCatalogAsync(true);
        return;
      }
      if(type=="set-pricing-auto-sync") {
        object val;
        if(message.TryGetValue("value",out val)&&val is bool) {
          preferences.PricingAutoSync=(bool)val;
          if(!verification)preferences.Save();
          if(preferences.PricingAutoSync)MaybeAutoSyncPricingCatalog();
          Publish();
        }
        return;
      }
      if(type=="reset-price-rules") {
        if(usageBilling!=null) {
          usageBilling.ResetPricingRules();
          cachedUsageDto=usageBilling.BuildControlCenterDto(CollectLiveQuotaMap(),PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder));
          Publish();
        }
        return;
      }
      if(type=="always-on-top") {
        object val;if(message.TryGetValue("value",out val)&&val is bool) {if(Model.SetAlwaysOnTop((bool)val))widget.Topmost=(bool)val;Publish();}
        return;
      }
      if(type=="side") {
        object val;if(message.TryGetValue("value",out val)&&val is string&&((string)val=="left"||(string)val=="right")) {
          preferences.Side=(string)val;
          if(!verification)preferences.Save();
          widget.Send("side",(string)val);Publish();
        }
        return;
      }
      if(type=="refresh"||type=="authorize"||type=="cancel-authorization"||type=="disconnect-account"||type=="resume-auto") {
        object appIdObj;
        if(message.TryGetValue("applicationId",out appIdObj)&&appIdObj is string&&PulseBackgroundPolicy.AcceptsApplication((string)appIdObj)) {
          string appId=(string)appIdObj;
          if(appId=="codex") {if(type=="refresh")Refresh();}
          else accounts.Command(appId,type);
          return;
        }
      }
      Command(message);
    }

    internal void ApplyPresence(bool running) {
      bool fsHidden=false;
      if(!verification&&preferences.FloatingVisibilityMode=="autoHideOnFullscreen") {
        fsHidden=IsForegroundFullscreen();
      }
      autoHiddenByFullscreen=fsHidden;
      bool visible=preferences.FloatingVisible&&!fsHidden&&PulseBackgroundPolicy.ShouldShow(background,running);
      if(visible&&!widget.IsVisible)widget.Show();else if(!visible&&widget.IsVisible)widget.Hide();
      widget.Opacity=1;
      SyncWin32HotKeys();
    }

    bool IsForegroundFullscreen() {
      try {
        IntPtr fg=GetForegroundWindow();
        if(fg==IntPtr.Zero)return false;
        uint fgPid;GetWindowThreadProcessId(fg,out fgPid);
        if(fgPid==(uint)Process.GetCurrentProcess().Id)return false;
        WIN_RECT wr;
        if(!GetWindowRect(fg,out wr))return false;
        int w=wr.Right-wr.Left,h=wr.Bottom-wr.Top;
        if(w<320||h<240)return false;
        var screen=Forms.Screen.FromHandle(fg);
        var b=screen.Bounds;
        return Math.Abs(wr.Left-b.Left)<=4&&Math.Abs(wr.Top-b.Top)<=4&&Math.Abs(w-b.Width)<=4&&Math.Abs(h-b.Height)<=4;
      } catch { return false; }
    }

    void SyncWin32HotKeys() {
      if(verification||disposed)return;
      try {
        var helper=new WindowInteropHelper(widget);
        IntPtr hwnd=helper.Handle;
        if(hwnd==IntPtr.Zero)return;
        if(hotKeySource==null) {
          hotKeySource=HwndSource.FromHwnd(hwnd);
          if(hotKeySource!=null)hotKeySource.AddHook(HotKeyWndProc);
          hotKeyHwnd=hwnd;
        }
        UnregisterHotKey(hwnd,HK_CONTROL_CENTER);
        UnregisterHotKey(hwnd,HK_FLOATING);
        UnregisterHotKey(hwnd,HK_ATTENTION);
        if(preferences.HotKeysEnabled) {
          RegisterHotKey(hwnd,HK_CONTROL_CENTER,MOD_ALT,(uint)'H');
          RegisterHotKey(hwnd,HK_FLOATING,MOD_ALT,(uint)'P');
          RegisterHotKey(hwnd,HK_ATTENTION,MOD_ALT,(uint)'N');
        }
      } catch { }
    }

    IntPtr HotKeyWndProc(IntPtr hwnd,int msg,IntPtr wParam,IntPtr lParam,ref bool handled) {
      if(msg==WM_HOTKEY) {
        int id=wParam.ToInt32();
        if(id==HK_CONTROL_CENTER) {
          if(controlCenter!=null&&controlCenter.IsVisible&&controlCenter.IsActive)controlCenter.Hide();
          else OpenControlCenter();
          handled=true;
        } else if(id==HK_FLOATING) {
          preferences.FloatingVisible=!preferences.FloatingVisible;
          if(!verification)preferences.Save();
          ApplyPresence(openApplications.Count>0);
          Publish();
          handled=true;
        } else if(id==HK_ATTENTION) {
          OpenControlCenter();
          handled=true;
        }
      }
      return IntPtr.Zero;
    }

    void ExportConfigWithDialog() {
      try {
        using(var dlg=new Forms.SaveFileDialog()) {
          dlg.Title="导出 HaloDock 配置文件（已自动剔除凭据）";
          dlg.Filter="JSON 文件 (*.json)|*.json";
          dlg.FileName="halodock-config.json";
          if(dlg.ShowDialog()!=Forms.DialogResult.OK)return;
          string ver=typeof(PulseLiveRuntime).Assembly.GetName().Version.ToString(3);
          string jsonText=preferences.ExportSafeConfigJson(ver);
          var parsed=new JavaScriptSerializer().Deserialize<object>(jsonText);
          if(PulseWindowSettings.ContainsForbiddenSecretKey(parsed)) {
            configTransferNotice="检测到敏感字段，已中止导出";return;
          }
          File.WriteAllText(dlg.FileName,jsonText,new System.Text.UTF8Encoding(false));
          configTransferNotice="已导出配置到 "+Path.GetFileName(dlg.FileName);
        }
      } catch(Exception ex) { configTransferNotice="导出失败："+ex.Message; }
    }

    void ImportConfigWithDialog() {
      try {
        using(var dlg=new Forms.OpenFileDialog()) {
          dlg.Title="选择 HaloDock 配置文件进行导入";
          dlg.Filter="JSON 文件 (*.json)|*.json";
          if(dlg.ShowDialog()!=Forms.DialogResult.OK)return;
          string incoming=File.ReadAllText(dlg.FileName);
          string backupDir=Path.Combine(Path.GetDirectoryName(PulseWindowSettings.FilePath),"backups");
          try {
            Directory.CreateDirectory(backupDir);
            string ver=typeof(PulseLiveRuntime).Assembly.GetName().Version.ToString(3);
            File.WriteAllText(Path.Combine(backupDir,"pre-import-"+DateTime.UtcNow.ToString("yyyyMMdd-HHmmss")+".json"),preferences.ExportSafeConfigJson(ver),new System.Text.UTF8Encoding(false));
          } catch { }
          string err;
          if(!preferences.TryApplySafeConfigJson(incoming,out err)) {
            configTransferNotice="导入失败："+(err??"格式错误");return;
          }
          if(!verification)preferences.Save();
          if(controlCenter!=null)controlCenter.ApplyTheme(preferences.ControlCenterTheme,preferences.FloatingSurfaceHex);
          widget.Send("surface-hex",preferences.FloatingSurfaceHex);
          widget.Send("apps-per-page",preferences.AppsPerPage);
          ApplyPresence(openApplications.Count>0);
          configTransferNotice="已导入配置并自动备份旧设置";
        }
      } catch(Exception ex) { configTransferNotice="导入失败："+ex.Message; }
    }

    static bool IsSemVerNewer(string candidate,string current) {
      string[] a=(candidate??"").Trim().TrimStart('v','V').Split('-')[0].Split('.');
      string[] b=(current??"").Trim().TrimStart('v','V').Split('-')[0].Split('.');
      int len=Math.Max(a.Length,b.Length);
      for(int i=0;i<len;i++) {
        int x=0,y=0;
        if(i<a.Length)int.TryParse(a[i],out x);
        if(i<b.Length)int.TryParse(b[i],out y);
        if(x!=y)return x>y;
      }
      return false;
    }

    void CheckGitHubUpdatesAsync() {
      if(updateState=="checking")return;
      updateState="checking";
      updateMessage="正在连接 GitHub Releases 检查最新版本…";
      string currentVer=typeof(PulseLiveRuntime).Assembly.GetName().Version.ToString(3);
      Task.Run(delegate {
        try {
          ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
          var req=(HttpWebRequest)WebRequest.Create("https://api.github.com/repos/Yueyuyu/halodock/releases/latest");
          req.Method="GET";
          req.Accept="application/vnd.github+json";
          req.UserAgent="HaloDock/"+currentVer;
          req.Timeout=12000;
          string body;
          using(var resp=(HttpWebResponse)req.GetResponse())
          using(var sr=new StreamReader(resp.GetResponseStream())) { body=sr.ReadToEnd(); }
          var obj=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(body);
          string tag=obj!=null&&obj.ContainsKey("tag_name")?Convert.ToString(obj["tag_name"]):"";
          string htmlUrl=obj!=null&&obj.ContainsKey("html_url")?Convert.ToString(obj["html_url"]):"https://github.com/Yueyuyu/halodock/releases";
          string ver=tag.Trim().TrimStart('v','V');
          widget.Dispatcher.BeginInvoke(new Action(delegate {
            updateReleaseUrl=string.IsNullOrEmpty(htmlUrl)?"https://github.com/Yueyuyu/halodock/releases":htmlUrl;
            if(!string.IsNullOrEmpty(ver)&&IsSemVerNewer(ver,currentVer)) {
              updateState="available";
              updateLatestVersion=ver;
              updateMessage="发现新版本 v"+ver+"（前往 Releases 核对 SHA256SUMS.txt 下载）";
            } else {
              updateState="up-to-date";
              updateLatestVersion=currentVer;
              updateMessage="当前 v"+currentVer+" 已是最新版本";
            }
            Publish();
          }));
        } catch(Exception ex) {
          widget.Dispatcher.BeginInvoke(new Action(delegate {
            updateState="failed";
            updateMessage="检查失败："+ex.Message;
            Publish();
          }));
        }
      });
    }

    void SetIcon(string id,string mode) {
      if(PulseDistribution.PublicBrand||!PulseBackgroundPolicy.AcceptsApplication(id)||!PulseAppearanceSettings.ValidMode(mode))return;
      if(verification)return;
      Model.Notice=appearance.Set(id,mode)?"":"图标选择保存失败，请重试；原设置未更改";Publish();
    }

    bool PresentationPrivacy { get { return preferences.FocusProfile=="presentationPrivacy"; } }

    internal void Publish() {
      if(!ready||disposed)return;
      var state=Model.Snapshot();
      // Only redact the outgoing copies. Keep live task navigation and cached data intact.
      bool privacy=PresentationPrivacy;
      if(privacy) {
        notifier.Reset();
        state.notice="";
        state.telemetry=null;
        foreach(var row in state.tasks) {
          row.title="演示隐私 · 任务标题已隐藏";
          row.detail="";
          row.tokPerSecond=null;
        }
      }
      var extraMap=new Dictionary<string,object>(StringComparer.OrdinalIgnoreCase);
      var extraRawMap=new Dictionary<string,object>(StringComparer.OrdinalIgnoreCase);
      if(!verification) {
        var ser=new JavaScriptSerializer();
        foreach(var item in accounts.Snapshots(appearance)) {
          var dict=ser.Deserialize<Dictionary<string,object>>(ser.Serialize(item));
          object idObj;
          if(dict!=null&&dict.TryGetValue("id",out idObj)&&idObj is string) {
            string aid=(string)idObj;
            if(privacy) {
              var account=dict["state"] as Dictionary<string,object>;
              if(account==null)continue;
              account["notice"]="";
              account["telemetry"]=null;
              account["sourceLabel"]="只读来源";
            }
            extraMap[aid]=dict["state"];
            extraRawMap[aid]=privacy?(object)dict:item;
          }
        }
      }

      string[] order=PulseWindowSettings.NormalizeAppOrder(preferences.AppOrder);
      var applications=new List<object>();
      for(int i=0;i<order.Length;i++) {
        string aid=order[i];
        if(aid=="codex") {
          if(openApplications.Contains("codex"))applications.Add(new {id="codex",iconMode=appearance.Get("codex"),state=state});
        } else if(!verification&&extraRawMap.ContainsKey(aid)) {
          applications.Add(extraRawMap[aid]);
        }
      }
      widget.Send("snapshot",new {schemaVersion=2,source="companion-live",sequence=state.sequence,applications=applications.ToArray()});

      if(controlCenter!=null) {
        var allApps=new List<object>();
        for(int i=0;i<order.Length;i++) {
          string id=order[i];
          object stObj=id=="codex"
            ?(object)state
            :(extraMap.ContainsKey(id)
              ?extraMap[id]
              :new {
                quotaState=PulseApplications.CanRead(id)?"unavailable":"unsupported",
                readMode="off",
                authState="signed-out",
                sourceLabel=PulseApplications.CanAuthorize(id)?"官方网页只读":(id=="antigravity"?"官方 agy CLI":"仅窗口识别")
              });
          allApps.Add(new {
            id=id,
            open=openApplications.Contains(id),
            canRead=id=="codex"||PulseApplications.CanRead(id),
            canAuthorize=PulseApplications.CanAuthorize(id),
            state=stObj
          });
        }

        object usageDto=privacy?null:cachedUsageDto;
        controlCenter.PushState(new {
          version=typeof(PulseLiveRuntime).Assembly.GetName().Version.ToString(3),
          codexPaused=preferences.CodexPaused,
          appOrder=order,
          applications=applications.ToArray(),
          allApplications=allApps.ToArray(),
          preferences=new {
            alwaysOnTop=Model.AlwaysOnTop,
            autoDock=preferences.AutoDock,
            pinned=preferences.Pinned,
            side=widget.Side,
            scale=widget.RenderScale,
            widgetVisible=widget.IsVisible,
            floatingVisible=preferences.FloatingVisible,
            livingMotion=preferences.LivingMotion,
            floatingNetworkMonitor=preferences.FloatingNetworkMonitor,
            appsPerPage=preferences.AppsPerPage,
            floatingSurfaceHex=preferences.FloatingSurfaceHex,
            floatingSurfaceLight=PulseWindowSettings.IsLightSurface(preferences.FloatingSurfaceHex),
            openControlCenterOnLaunch=preferences.OpenControlCenterOnLaunch,
            silentLoginLaunch=preferences.SilentLoginLaunch,
            hotKeysEnabled=preferences.HotKeysEnabled,
            floatingVisibilityMode=preferences.FloatingVisibilityMode,
            floatingDisplayMode=preferences.FloatingDisplayMode,
            focusProfile=preferences.FocusProfile,
            appLanguage=preferences.AppLanguage,
            configTransferNotice=configTransferNotice,
            updateState=updateState,
            updateMessage=updateMessage,
            updateLatestVersion=updateLatestVersion,
            pricingAutoSync=preferences.PricingAutoSync,
            pricingSyncState=pricingSyncState,
            pricingSyncMessage=pricingSyncMessage,
            controlCenterTheme=preferences.ControlCenterTheme
          },
          network=networkMonitor!=null?networkMonitor.Snapshot:null,
          usage=usageDto
        });
      }
      if(!verification) {
        // 仅运维元数据；不记录账户响应、任务标题或凭据。
        try {File.WriteAllText(Path.Combine(Path.GetDirectoryName(PulseWindowSettings.FilePath),"pulse-runtime.json"),new JavaScriptSerializer().Serialize(new {pid=Process.GetCurrentProcess().Id,updatedAtUtc=DateTime.UtcNow.ToString("o"),background=background,visible=widget.IsVisible,showInTaskbar=widget.ShowInTaskbar,quotaState=state.quotaState,tasksState=state.tasksState,applications=PulseApplications.Ids.Where(openApplications.Contains).ToArray(),iconMode=appearance.Get("codex")}));} catch { }
      }
    }

    void StopClient() {var old=client;client=null;if(old!=null)old.Dispose();notifier.Reset();}
    public void Dispose() {
      if(disposed)return;disposed=true;timer.Stop();
      if(hotKeyHwnd!=IntPtr.Zero) {
        try { UnregisterHotKey(hotKeyHwnd,HK_CONTROL_CENTER);UnregisterHotKey(hotKeyHwnd,HK_FLOATING);UnregisterHotKey(hotKeyHwnd,HK_ATTENTION); } catch { }
      }
      if(hotKeySource!=null) { try { hotKeySource.RemoveHook(HotKeyWndProc); } catch { } hotKeySource=null; }
      if(networkMonitor!=null)networkMonitor.Dispose();
      if(reopenWait!=null)reopenWait.Unregister(null);
      if(reopenSignal!=null)reopenSignal.Dispose();
      if(controlCenter!=null)controlCenter.ForceClose();
      accounts.Changed-=OnAccountsChanged;accounts.Dispose();StopClient();notifier.Dispose();tray.Visible=false;tray.Dispose();trayArtwork.Dispose();
      widget.Command-=Command;widget.Ready-=Start;widget.PlacementChanged-=SavePlacement;
    }
  }
}
