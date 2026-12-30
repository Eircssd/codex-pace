using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace CodexPace;
static class Program {
    [STAThread] static void Main(string[] args) {
        ApplicationConfiguration.Initialize();
        using var mutex=new Mutex(true,"Local\\CodexPace.Windows",out var first);
        if(!first)return;
        Application.Run(new TrayContext(args.Contains("--demo")));
    }
}

sealed class TrayContext : ApplicationContext {
    readonly NotifyIcon tray=new();
    readonly System.Windows.Forms.Timer poll=new(){Interval=300_000};
    readonly System.Windows.Forms.Timer tick=new(){Interval=60_000};
    readonly CancellationTokenSource lifetime=new();
    readonly bool demo;
    Icon? icon;
    DetailForm? detail;
    IReadOnlyList<Quota> quotas=[];
    DateTimeOffset? lastSuccess;
    string? error;
    bool busy;
    public TrayContext(bool demo) {
        this.demo=demo;
        tray.Visible=true;
        tray.MouseClick+=(s,e)=>{if(e.Button==MouseButtons.Left)Toggle();};
        var menu=new ContextMenuStrip();
        menu.Items.Add("查看额度",null,(_,_)=>Toggle());
        menu.Items.Add("立即刷新",null,(_,_)=>Refresh());
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("退出 Codex Pace",null,(_,_)=>ExitThread());
        tray.ContextMenuStrip=menu;
        poll.Tick+=(_,_)=>Refresh();tick.Tick+=(_,_)=>Render();
        poll.Start();tick.Start();
        if(demo){var now=DateTimeOffset.UtcNow;quotas=[new("每周限额",62,604800,now.AddSeconds(344736)),new("5 小时限额",23,18000,now.AddSeconds(10800))];lastSuccess=now;Render();} else { Render(); var initial=new System.Windows.Forms.Timer(){Interval=100}; initial.Tick+=(_,_)=>{initial.Stop();initial.Dispose();Refresh();}; initial.Start(); }
    }
    void Toggle() {
        if(detail is {Visible:true}) {detail.Hide();return;}
        detail??=new DetailForm(Refresh);
        Render();detail.ShowNear(Cursor.Position);
        if(lastSuccess==null||DateTimeOffset.UtcNow-lastSuccess>TimeSpan.FromMinutes(5))Refresh();
    }
    async void Refresh() {
        if(busy||demo||lifetime.IsCancellationRequested)return;
        busy=true;Render();
        try {
            var cli=CodexClient.Find()??throw new InvalidOperationException("未找到 Codex CLI，请先安装登录。");
            var next=await CodexClient.ReadAsync(cli,lifetime.Token);
            if(next.Count==0) throw new InvalidOperationException("未获取可报告的 Codex 额度");
            quotas=next;lastSuccess=DateTimeOffset.Now;error=null;
        } catch(OperationCanceledException) {error="查询超时，请稍后刷新";} catch(Exception e) when (e is IOException or InvalidOperationException or System.ComponentModel.Win32Exception) {
            error="额度暂不可用，请检查登录或 CLI";
        } finally {busy=false;if(!lifetime.IsCancellationRequested)Render();}
    }
    void Render() {
        var now=DateTimeOffset.UtcNow;
        var q=Quota.Limiting(quotas,now);
        var status=error!=null||q==null ? "unknown":q.Status(now);
        var next=MakeIcon(status,q==null||error!=null?null:q.Used);
        tray.Icon=next;icon?.Dispose();icon=next;
        var info=q==null?"Codex Pace: —/—%":$"Codex Pace: {(error!=null?"~":"")}{q.Used:0}/{Quota.Percent(q.Elapsed(now))}%";
        if(q!=null)info+=$" · {q.Name}";
        // NotifyIcon's native tooltip supports a maximum of 63 chars across Windows versions.
        tray.Text=info.Length>63?info[..63]:info;
        if(detail!=null)detail.Update(quotas,lastSuccess,error,busy);
    }
    static Icon MakeIcon(string status,double? used) {
        using var bmp=new Bitmap(32,32);using var g=Graphics.FromImage(bmp);g.SmoothingMode=SmoothingMode.AntiAlias;g.Clear(Color.Transparent);
        using var ring=new SolidBrush(Color.FromArgb(240,255,255,255));g.FillEllipse(ring,0,0,32,32);
        using var fill=new SolidBrush(Palette.Status(status));g.FillEllipse(fill,2,2,28,28);
        // A numeric badge keeps the left-hand quota value visible without an overlay.
        // The small native tray cannot comfortably carry both numbers; hover has the exact pair.
        var number=used.HasValue?(used.Value>=100?"100":Math.Floor(used.Value).ToString("0")):"—";
        using var font=new Font("Segoe UI",number.Length>=3?13:19,FontStyle.Bold,GraphicsUnit.Pixel);
        using var white=new SolidBrush(Color.White);
        using var center=new StringFormat(){Alignment=StringAlignment.Center,LineAlignment=StringAlignment.Center};
        g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        g.DrawString(number,font,white,new RectangleF(0,0,32,32),center);
        var ptr=bmp.GetHicon();try{using var temp=Icon.FromHandle(ptr);return (Icon)temp.Clone();}finally{DestroyIcon(ptr);}
    }
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr hIcon);
    protected override void ExitThreadCore() {
        lifetime.Cancel();poll.Stop();tick.Stop();tray.Visible=false;tray.Dispose();icon?.Dispose();detail?.Dispose();poll.Dispose();tick.Dispose();lifetime.Dispose();base.ExitThreadCore();
    }
}
static class Palette {
    public static Color Status(string s)=>s switch{"green"=>Color.FromArgb(23,139,80),"orange"=>Color.FromArgb(204,107,13),"red"=>Color.FromArgb(205,46,57),_=>Color.FromArgb(130,137,147)};
    public static bool Dark() {try {return Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",1) is 0;} catch{return false;}}
}

sealed class DetailForm : Form {
    readonly Action refresh;
    readonly Button refreshBtn=new(){Text="刷新",AutoSize=false};
    IReadOnlyList<Quota> quotas=[];
    DateTimeOffset? lastSuccess;string? error;bool busy;
    Color ink,muted,blue,track,bg;
    bool dark;
    public DetailForm(Action refresh) {
        this.refresh=refresh;
        Text="Codex Pace";FormBorderStyle=FormBorderStyle.FixedSingle;ControlBox=false;ShowInTaskbar=false;StartPosition=FormStartPosition.Manual;
        AutoScaleMode=AutoScaleMode.Dpi;DoubleBuffered=true;ClientSize=new Size(340,355);TopMost=true;
        Font=new Font("Segoe UI",10);AccessibleName="Codex Pace 额度监控";
        Controls.Add(refreshBtn);refreshBtn.Click+=(_,_)=>refresh();
        Deactivate+=(_,_)=>Hide();
        FormClosing+=(_,e)=>{if(e.CloseReason==CloseReason.UserClosing){e.Cancel=true;Hide();}};
        KeyPreview=true;KeyDown+=(_,e)=>{if(e.KeyCode==Keys.Escape)Hide();};
        ApplyTheme();
    }
    void ApplyTheme() {
        dark=Palette.Dark();ink=dark?Color.FromArgb(247,248,249):Color.FromArgb(24,30,39);
        muted=dark?Color.FromArgb(191,199,210):Color.FromArgb(87,97,111);
        blue=dark?Color.FromArgb(119,187,255):Color.FromArgb(0,104,219);
        track=dark?Color.FromArgb(72,79,90):Color.FromArgb(219,226,235);
        bg=dark?Color.FromArgb(32,36,43):Color.FromArgb(249,250,252);BackColor=bg;
        refreshBtn.FlatStyle=FlatStyle.Flat;refreshBtn.FlatAppearance.BorderColor=track;refreshBtn.ForeColor=ink;refreshBtn.BackColor=bg;
    }
    protected override void OnHandleCreated(EventArgs e) {
        base.OnHandleCreated(e);int radius=2;try{DwmSetWindowAttribute(Handle,33,ref radius,sizeof(int));}catch(DllNotFoundException){} catch(EntryPointNotFoundException){}
    }
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd,int attr,ref int value,int size);
    public void ShowNear(Point cursor) {
        ApplyTheme();var area=Screen.FromPoint(cursor).WorkingArea;
        Location=new Point(Math.Clamp(cursor.X-Width/2,area.Left,Math.Max(area.Left,area.Right-Width)),Math.Clamp(cursor.Y-Height-10,area.Top,Math.Max(area.Top,area.Bottom-Height)));
        Show();Activate();Update(quotas,lastSuccess,error,busy);
    }
    public void Update(IReadOnlyList<Quota> list,DateTimeOffset? date,string? failure,bool loading) {
        quotas=list;lastSuccess=date;error=failure;busy=loading;ApplyTheme();
        var now=DateTimeOffset.UtcNow;var main=Quota.Limiting(quotas,now);
        var others=main==null?0:list.Count(q=>q!=main&&(q.ResetAt==null||q.ResetAt>now));
        var h=main==null?190:355+others*92;
        var desired=new Size(ScalePx(340),ScalePx(h));if(ClientSize!=desired)ClientSize=desired;
        refreshBtn.Bounds=new Rectangle(ScalePx(260),ClientSize.Height-ScalePx(42),ScalePx(60),ScalePx(27));
        refreshBtn.Enabled=!busy;
        AccessibleDescription=main==null?"额度不可用":$"{main.Name}，已用 {main.Used:0}%，时间 {Quota.Percent(main.Elapsed(now),2)}%";
        Invalidate();
    }
    int ScalePx(float px)=>(int)Math.Round(px*DeviceDpi/96f);
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);var g=e.Graphics;g.ScaleTransform(DeviceDpi/96f,DeviceDpi/96f);g.SmoothingMode=SmoothingMode.AntiAlias;
        g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        var now=DateTimeOffset.UtcNow;var q=Quota.Limiting(quotas,now);
        Label(g,"Codex Pace",20,18,17,ink,true);RightLabel(g,q?.Name??"额度监控",320,25,11,muted);
        Line(g,20,53,320);
        if(q==null) {Label(g,busy?"正在获取额度…":"暂时无法获取额度",20,75,15,ink,true);Label(g,error??"请确认 Codex 已安装并登录",20,108,11,muted);Label(g,"未知额度不显示为 0%",20,128,10,muted);return;}
        var color=Palette.Status(error!=null?"unknown":q.Status(now));
        if(dark&&error==null)color=q.Status(now) switch {"green"=>Color.FromArgb(91,220,149),"orange"=>Color.FromArgb(255,176,75),"red"=>Color.FromArgb(255,113,122),_=>muted};
        var used=$"{q.Used:0}%";Label(g,used,20,63,38,ink,true);
        RightLabel(g,$"剩余 {Math.Max(0,100-q.Used):0}%",320,88,12,muted);
        Label(g,$"额度 {q.Used:0}%",20,126,12,color,true);RightLabel(g,$"时间 {Quota.Percent(q.Elapsed(now),2)}%",320,126,12,blue);
        Meter(g,q,now,color,151);
        var elapsed=q.Elapsed(now);var delta=elapsed.HasValue?q.Used-elapsed.Value:0;
        var deltaText=elapsed==null?"时间进度不可用":Math.Abs(delta)<.05?"进度同步":$"{(delta>=0?"超前":"余量")} {Math.Abs(delta):0.##} 个百分点";
        FillRounded(g,new RectangleF(20,178,300,30),10,Color.FromArgb(24,color));Label(g,deltaText,31,185,12,color,true);
        Line(g,20,222,320);
        Label(g,"距离重置",20,235,11,muted);RightLabel(g,q.DurationSeconds>=86400?"日均可用":"剩余比例",320,235,11,muted);
        Label(g,Quota.Remaining(q,now),20,253,15,ink,true);
        var avg=q.DurationSeconds>=86400?(q.ResetAt is {} t && t>now?$"{Math.Max(0,100-q.Used)/Math.Max(1,(t-now).TotalDays):0.0}%":"—"):$"{Math.Max(0,100-q.Used):0}%";
        RightLabel(g,avg,320,253,15,ink,true);Label(g,q.ResetAt?.ToLocalTime().ToString("M月d日 HH:mm")??"—",20,277,11,muted);
        if(q.DurationSeconds>=86400)RightLabel(g,"占本周期总额度",320,277,10,muted);
        var bottom=297;
        foreach(var other in quotas.Where(v=>v!=q&&(v.ResetAt==null||v.ResetAt>now))) {
            var c=Palette.Status(error!=null?"unknown":other.Status(now));
            Line(g,20,bottom,320);Label(g,other.Name,20,bottom+13,12,ink,true);RightLabel(g,$"{other.Used:0}/{Quota.Percent(other.Elapsed(now))}%",320,bottom+13,12,c,true);
            Meter(g,other,now,c,bottom+39);Label(g,$"重置 {other.ResetAt?.ToLocalTime():M月d日 HH:mm} · {Quota.Remaining(other,now)}",20,bottom+61,10,muted);bottom+=92;
        }
        Line(g,20,bottom,320);Label(g,error!=null?"~ 显示上次数据":busy?"正在刷新…":$"{lastSuccess:HH:mm} 更新",20,bottom+15,10,muted);
    }
    void Meter(Graphics g,Quota q,DateTimeOffset now,Color color,float y) {
        FillRounded(g,new RectangleF(20,y,300,10),5,track);float w=(float)(300*Math.Clamp(q.Used,0,100)/100);
        if(w>0)FillRounded(g,new RectangleF(20,y,w,10),Math.Min(5,w/2),color);
        if(q.Elapsed(now) is {} p)FillRounded(g,new RectangleF(Math.Clamp(20+(float)(p*3)-1,20,317),y-4,2.5f,18),1.25f,blue);
    }
    void Line(Graphics g,float x,float y,float end){using var pen=new Pen(track);g.DrawLine(pen,x,y,end,y);}
    static void Label(Graphics g,string text,float x,float y,float size,Color color,bool bold=false) {using var font=new Font("Segoe UI",size,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel);using var b=new SolidBrush(color);g.DrawString(text,font,b,x,y);}
    static void RightLabel(Graphics g,string text,float x,float y,float size,Color color,bool bold=false) {using var font=new Font("Segoe UI",size,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel);using var b=new SolidBrush(color);using var format=new StringFormat(){Alignment=StringAlignment.Far};g.DrawString(text,font,b,new PointF(x,y),format);}
    static void FillRounded(Graphics g,RectangleF r,float radius,Color color){using var b=new SolidBrush(color);if(radius<.5f){g.FillRectangle(b,r);return;}using var p=new GraphicsPath();float d=radius*2;p.AddArc(r.X,r.Y,d,d,180,90);p.AddArc(r.Right-d,r.Y,d,d,270,90);p.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);p.AddArc(r.X,r.Bottom-d,d,d,90,90);p.CloseFigure();g.FillPath(b,p);}
}
