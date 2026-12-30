using CodexPace;
using System.Text.Json;
static void Check(bool ok,string t) {if(!ok)throw new Exception(t);}
var now=DateTimeOffset.FromUnixTimeSeconds(2000000000);
var r=JsonSerializer.SerializeToElement(new {rateLimits=new {planType="plus",primary=new {usedPercent=23,windowDurationMins=300,resetsAt=2000010800},secondary=new {usedPercent=62,windowDurationMins=10080,resetsAt=2000344736}}});
var q=Quota.Parse(r);Check(q.Count==2,"dual");Check(Quota.Limiting(q,now)!.Used==62,"limit");Check(Math.Abs(q[0].Elapsed(now)!.Value-40)<.001,"5h elapsed");Check(q[0].Status(now)=="green","green");Check(q[1].Status(now)=="orange","orange");Check((q[1] with {Used=95}).Status(now)=="red","red");Check(Quota.Limiting([q[1] with {ResetAt=now},q[0]],now)==q[0],"expired");
using var j=JsonDocument.Parse("""{"rateLimits":{"primary":{"usedPercent":0},"secondary":null}}""");q=Quota.Parse(j.RootElement);Check(q.Count==1 && q[0].Used==0 && q[0].Elapsed(now)==null && q[0].Status(now)=="unknown","zero and unknown");
using var bad=JsonDocument.Parse("""{"rateLimits":{"primary":{"usedPercent":true},"secondary":{"usedPercent":-1}}}""");Check(Quota.Parse(bad.RootElement).Count==0,"bad windows");Console.WriteLine("PASS: Plus simulation, two windows, color, rollover, zero and invalid values");
if(args.Length==2&&args[0]=="--cli"){var live=await CodexClient.ReadAsync(args[1]);Check(live.Count>0,"live CLI");Console.WriteLine($"PASS: read-only local app-server protocol, {live.Count} quota window(s)");}
