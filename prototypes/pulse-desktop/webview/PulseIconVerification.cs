using System;
using System.Collections.Generic;
using System.Drawing;
using System.Reflection;

namespace CodexCompanion.PulseWebPreview {
  internal static class PulseIconVerification {
    internal static void Run(List<string> checks) {
      // 直接读取已编译的 HaloDock 原创图标资源，不创建托盘，不依赖当前机器缩放，不写真实设置。
      foreach(int size in new[]{16,20,24,28,32,40,48,64}) {
        using(var icon=PulseTrayIcon.Load(size))
        using(var bitmap=icon.ToBitmap()) {
          if(icon.Width!=size||icon.Height!=size)throw new Exception("托盘图标缺少精确尺寸："+size);
          if(bitmap.GetPixel(0,0).A!=0)throw new Exception("图标透明边界丢失");
          int green=0,blue=0,light=0,antialias=0;
          for(int y=0;y<size;y++)for(int x=0;x<size;x++) {
            Color pixel=bitmap.GetPixel(x,y);
            if(pixel.A>128&&pixel.G>140&&pixel.B>80&&pixel.R<120)green++;
            if(pixel.A>128&&pixel.B>150&&pixel.R<150&&pixel.G<215)blue++;
            if(pixel.A>128&&pixel.R>160&&pixel.G>160&&pixel.B>160)light++;
            if(pixel.A>0&&pixel.A<255)antialias++;
          }
          if(green<8||blue<4||light<3||antialias<4)throw new Exception("HaloDock 图标双环、星核或透明抗锯齿丢失："+size);
        }
      }
      using(var icon=Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location)) {
        if(icon==null)throw new Exception("EXE 缺少原生应用图标");
        using(var bitmap=icon.ToBitmap()) {
          int green=0,blue=0;
          for(int y=0;y<bitmap.Height;y++)for(int x=0;x<bitmap.Width;x++) {
            Color pixel=bitmap.GetPixel(x,y);
            if(pixel.A>128&&pixel.G>140&&pixel.B>80&&pixel.R<120)green++;
            if(pixel.A>128&&pixel.B>150&&pixel.R<150&&pixel.G<215)blue++;
          }
          if(green<8||blue<4)throw new Exception("EXE 图标仍是系统占位图标");
        }
      }
      checks.Add("pulse-icons-native-executable-exact-tray-sizes-alpha-color-trace");
    }
  }
}
