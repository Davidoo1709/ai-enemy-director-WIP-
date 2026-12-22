using System.IO.Compression;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using EnemyDirector.Setup;

static class Program
{
    static void Check(bool ok,string why) { if (!ok) throw new Exception(why); }
    public static async Task Main(string[] args)
    {
        if (args.Length>0 && args[0]=="--assets")
        {
            string data=args[Array.IndexOf(args,"--data")+1];
            using var stop=new CancellationTokenSource(TimeSpan.FromSeconds(45));
            Directory.CreateDirectory(data);
            string behaviour=Path.Combine(data,"fixture.behaviour"), kind=File.Exists(behaviour) ? File.ReadAllText(behaviour) : "";
            if (kind=="before 0.34") { OldHost(data,stop.Token); return; }
            using var running=new EnemyDirector.Shared.HostControl(data,typeof(Program).Assembly.Location,stop);
            if (kind!="") await Task.Delay(2000);
            if (kind=="fails late") Environment.Exit(5);
            string ready=Path.Combine(data,"fixture.pid");
            File.WriteAllLines(ready+".tmp",[Environment.ProcessId.ToString(),typeof(Program).Assembly.Location, args.Contains("--legacy-rcon-port") ? "rcon" : "udp",
                args.Contains("--model-mode") ? args[Array.IndexOf(args,"--model-mode")+1] : "none", args[Array.IndexOf(args,"--device")+1]]);
            File.Move(ready+".tmp",ready,true);
            running.Ready();
            try { await Task.Delay(Timeout.Infinite,stop.Token); } catch(OperationCanceledException) { }
            return;
        }
        string scratch=Directory.CreateTempSubdirectory("fed-recovery-").FullName;
        try
        {
            string customMods=Path.Combine(scratch,"Mods auf zweitem Laufwerk");
            string[] normal=["-applaunch","427520","--enable-lua-udp","61345"];
            Check(Installation.SteamStart("steam.exe",null).ArgumentList.SequenceEqual(normal),"regular Steam arguments");
            Check(Installation.SteamStart("steam.exe",customMods).ArgumentList.SequenceEqual([..normal,"--mod-directory",customMods]),"custom Factorio mod directory");
            var ordinary = Path.Combine(scratch,"ordinary.ini");
            const string settings = "[path]\r\nread-data=__PATH__system-read-data__\r\nwrite-data=__PATH__system-write-data__\r\n[graphics]\r\nvsync=false\r\n[other]\r\n; local-rcon-password=\r\nlocal-rcon-socket=0.0.0.0:0\r\n[sound]\r\nvolume=0.75\r\n";
            File.WriteAllText(ordinary,settings);
            string privateDir = Path.Combine(scratch,"private host");
            var connection = LocalGameLink.Prepare(privateDir,ordinary);
            string secret = File.ReadAllText(connection.KeyFile).Trim();
            string ini = File.ReadAllText(connection.Config);
            Check(secret.Length == 64 && ini.Contains("local-rcon-password="+secret) &&
                ini.Contains("local-rcon-socket=127.0.0.1:61346") && ini.Contains("volume=0.75") &&
                File.ReadAllText(ordinary)==settings,"private Factorio config, original and local secret");
            Check(Installation.SteamStart("steam.exe",customMods,connection.Config).ArgumentList.SequenceEqual(
                [..normal,"--mod-directory",customMods,"--config",connection.Config]),"2.0 multiplayer Steam args");
            File.AppendAllText(connection.Config,"\r\n[qa]\r\nkeep=1\r\n");
            var second = LocalGameLink.Prepare(privateDir,ordinary);
            Check(second==connection && File.ReadAllText(second.KeyFile).Trim()==secret &&
                File.ReadAllText(second.Config).Contains("keep=1"),"repeated launch preserves private game settings");
            var secretAcl = new FileInfo(connection.KeyFile).GetAccessControl();
            var user = WindowsIdentity.GetCurrent().User!;
            Check(secretAcl.GetAccessRules(true,true,typeof(SecurityIdentifier)).Cast<FileSystemAccessRule>()
                .All(rule=>rule.AccessControlType!=AccessControlType.Allow || rule.IdentityReference.Equals(user)),
                "private secret can only be read by the installing Windows user");
            PreferredSeries(scratch);
            await Install(scratch);
            await RetiredBackend(scratch);
            await UpdateChecks.RunAsync(scratch);
            Ports();
            await ShortcutLaunch(scratch,false);
            await ShortcutLaunch(scratch,true);
            await StalledDownload(scratch);
            Console.WriteLine("PASS managed payload pins and repair, legacy slot migration and rollback, engine update with retired backend, updates from two models and from Laya alone, cleaning of old bundles and downloads, broken download, full disk, verified launch paths, portable setup copies, receipt recovery, device rebinding, stalled HTTP and resumed downloads.");
        }
        finally { Directory.Delete(scratch,true); }
    }
    // A host before 0.34 has these two events and never says that it is ready. Its names must stay as they are.
    static void OldHost(string data,CancellationToken stop)
    {
        static string Key(string path) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(Path.GetFullPath(path).ToUpperInvariant())));
        var scope=new NamedWaitHandleOptions { CurrentUserOnly=true, CurrentSessionOnly=true };
        using var stopEvent=new EventWaitHandle(false,EventResetMode.ManualReset,"FactorioEnemyDirector-Stop-"+Key(data),scope);
        using var running=new EventWaitHandle(false,EventResetMode.ManualReset,"FactorioEnemyDirector-Running-"+Key(data)+"-"+Key(typeof(Program).Assembly.Location),scope);
        WaitHandle.WaitAny([stopEvent,stop.WaitHandle]);
    }
    // Setup reports a start only once the host listens, however long that takes, and a failure also when it comes late.
    static void HostReadiness(Installation kit,int port)
    {
        string behaviour=Path.Combine(kit.Data,"fixture.behaviour"), pid=Path.Combine(kit.Data,"fixture.pid");
        TimeSpan Start(string kind)
        {
            kit.StopHost();
            File.Delete(pid);
            File.WriteAllText(behaviour,kind);
            var clock=System.Diagnostics.Stopwatch.StartNew();
            kit.StartHost(hostPort:port);
            return clock.Elapsed;
        }
        try
        {
            Start("slow");
            Check(File.Exists(pid),"setup waits for a host that needs two seconds to listen");
            Check(Refused(()=>Start("fails late"))?.Contains("exited with code 5")==true,"a host that fails after two seconds has not started");
            Check(Start("before 0.34")<TimeSpan.FromSeconds(8),"a host before 0.34 is not waited for");
        }
        finally { kit.StopHost(); File.Delete(behaviour); File.Delete(pid); }
    }
    static int FreePort(bool tcp=false)
    {
        using var probe=new Socket(AddressFamily.InterNetwork,tcp ? SocketType.Stream : SocketType.Dgram,tcp ? ProtocolType.Tcp : ProtocolType.Udp);
        probe.Bind(new IPEndPoint(IPAddress.Loopback,0));
        return ((IPEndPoint)probe.LocalEndPoint!).Port;
    }
    static string? Refused(Action start)
    {
        try { start(); return null; } catch (IOException e) { return e.Message; }
    }
    static void Ports()
    {
        int free=FreePort();
        LocalPorts.RequireHost(free);
        LocalPorts.RequireGame(true,free,FreePort(tcp:true));
        foreach (var address in new[]{IPAddress.Loopback,IPAddress.Any})
        {
            using var udp=new Socket(AddressFamily.InterNetwork,SocketType.Dgram,ProtocolType.Udp){ExclusiveAddressUse=true};
            udp.Bind(new IPEndPoint(address,0));
            int held=((IPEndPoint)udp.LocalEndPoint!).Port;
            string taken=$"UDP port {held}, which the model host needs, is in use by another program";
            Check(Refused(()=>LocalPorts.RequireHost(held))?.StartsWith(taken)==true,"a taken host port is named, held on "+address);
            Check(Refused(()=>LocalPorts.RequireGame(false,held,free))?.StartsWith(taken.Replace("the model host","Factorio"))==true,"a taken game port is named");
        }
        using var tcp=new TcpListener(IPAddress.Loopback,0);
        tcp.Start();
        int console=((IPEndPoint)tcp.LocalEndpoint).Port;
        Check(Refused(()=>LocalPorts.RequireGame(true,free,console))?.StartsWith($"TCP port {console}, which Factorio needs")==true,"a taken console port is named");
        LocalPorts.RequireGame(false,free,console);
        Check(LocalPorts.Refusal(LocalPorts.Game,ProtocolType.Udp,"Factorio",true).EndsWith("protocol=udp startport=61344 numberofports=2") &&
            LocalPorts.Refusal(LocalGameLink.Port,ProtocolType.Tcp,"Factorio",true).EndsWith("protocol=tcp startport=61346 numberofports=1") &&
            LocalPorts.Refusal(50000,ProtocolType.Udp,"the model host",true).EndsWith("protocol=udp startport=50000 numberofports=1"),
            "a port that Windows reserved comes with the command that keeps it");
    }
    static async Task ShortcutLaunch(string temp,bool nativeUdp)
    {
        var kit=new Installation(Path.Combine(temp,nativeUdp ? "2.1 shortcut launch" : "2.0 shortcut launch"));
        const string relative="bundles/shortcut";
        var slot=Directory.CreateDirectory(Path.Combine(kit.Root,relative)).FullName;
        var fixture=Path.Combine(AppContext.BaseDirectory,"InstallRecoveryChecks");
        List<FileStamp> files=[];
        foreach (string suffix in new[]{".dll",".deps.json",".runtimeconfig.json"})
        {
            string name="EnemyDirector.Host"+suffix;
            string path=Path.Combine(slot,name);
            File.Copy(fixture+suffix,path);
            files.Add(new(name,await ArtifactCache.HashAsync(path,default),new FileInfo(path).Length));
        }
        File.WriteAllText(Path.Combine(slot,"receipt.json"),JsonSerializer.Serialize(new Receipt("fixture",files.ToArray())));
        // A slot of a release with two models can need its model mode, and its host still knows the option.
        string? mode=nativeUdp ? null : "compact";
        File.WriteAllText(Path.Combine(kit.Root,"active.json"),JsonSerializer.Serialize(new InstallationState(new(relative,"cpu","cpu",mode),null)));
        string id="fixture-cpu-"+new string('e',32);
        var older=Directory.CreateDirectory(Path.Combine(kit.Root,"bundles",id)).FullName;
        File.WriteAllText(Path.Combine(older,"llama.dll"),"old");
        File.WriteAllText(Path.Combine(older,"receipt.json"),JsonSerializer.Serialize(new Receipt("fixture-cpu-x-y",[new("llama.dll",new string('0',64),3)])));
        if (nativeUdp) UpdateChecks.Works(kit,relative);
        var pid=Path.Combine(kit.Data,"fixture.pid");
        int port=FreePort();
        if (nativeUdp) kit.RememberLaunch(false,port,Path.Combine(temp,"fresh 2.1 mods"));
        using (new UdpClient(new IPEndPoint(IPAddress.Loopback,port)))
            Check(Refused(()=>kit.StartHost(hostPort:port))?.Contains("UDP port "+port)==true && !File.Exists(pid),"no host is started for a port that is taken");
        if (nativeUdp) HostReadiness(kit,port);
        var first=kit.StartHost(hostPort:nativeUdp ? null : port);
        Check(SpinWait.SpinUntil(()=>File.Exists(pid),TimeSpan.FromSeconds(15)),"managed fixture started");
        var readiness=File.ReadAllLines(pid);
        using var process=System.Diagnostics.Process.GetProcessById(int.Parse(readiness[0]));
        System.Diagnostics.Process? replacement=null;
        try
        {
            Check(EnemyDirector.Shared.HostControl.IsRunning(kit.Data,Path.Combine(slot,"EnemyDirector.Host.dll")),
                "fixture registered its matching running entry: "+readiness[1]);
            Check(nativeUdp ? first.Config==null && readiness[2]=="udp" : File.Exists(first.Config) && readiness[2]=="rcon",
                "fresh shortcut launches the transport selected at installation");
            Check(readiness[3]==(mode ?? "none"),"only a slot with a recorded Laya mode passes it to its host");
            Check(Directory.Exists(older)!=nativeUdp,"a launch removes older bundles once the active one has worked");
            string mods=Path.Combine(temp,"custom mod profile");
            kit.StartHost(modDirectory:mods);
            var next=new Installation(kit.Root).StartHost();
            Check(next.ModDirectory==mods && next.Config==first.Config &&
                !process.HasExited && Installation.SteamStart("steam.exe",next.ModDirectory,next.Config).ArgumentList.Contains(mods),
                "shortcut reuses the selected Steam mod directory and host without restarting its process");
            // A new graphics card gets a new device. The host that runs since the sign-in still has the old one.
            string started=Path.Combine(kit.Root,"host-start.json");
            var state=kit.Read()!;
            File.WriteAllText(Path.Combine(kit.Root,"active.json"),JsonSerializer.Serialize(state with { Current=state.Current with { Device="Vulkan1" } }));
            new Installation(kit.Root).StartHost();
            var rebound=File.ReadAllLines(pid);
            Check(process.WaitForExit(15000) && rebound[4]=="Vulkan1","a running host is replaced when its device is not the verified one");
            new Installation(kit.Root).StartHost();
            Check(File.ReadAllLines(pid)[0]==rebound[0],"the host with the verified device keeps running");
            // The file of an earlier release does not name the device.
            var fields=System.Text.Json.Nodes.JsonNode.Parse(File.ReadAllText(started))!.AsObject();
            Check(fields.Remove("Device"),"the device of the running host is on record");
            File.WriteAllText(started,fields.ToJsonString());
            new Installation(kit.Root).StartHost();
            Check(File.ReadAllLines(pid)[0]!=rebound[0],"a host with an unknown device is replaced");
            kit.RememberLaunch(nativeUdp,port,mods);
            var switched=new Installation(kit.Root).StartHost();
            Check(process.WaitForExit(15000) && (switched.Config!=null)==nativeUdp &&
                SpinWait.SpinUntil(()=>File.ReadAllLines(pid)[2]==(nativeUdp ? "rcon" : "udp"),TimeSpan.FromSeconds(15)),
                "after switching series the shortcut replaces the previous host with the selected transport");
            replacement=System.Diagnostics.Process.GetProcessById(int.Parse(File.ReadAllLines(pid)[0]));
        }
        finally {
            kit.StopHost();
            using(replacement) Check(process.WaitForExit(15000) && (replacement?.WaitForExit(15000) ?? true),"fixture hosts stopped");
        }
    }
    static void PreferredSeries(string temp)
    {
        var kit=new Installation(Path.Combine(temp,"fresh 2.1 shortcut"));
        string mods=Path.Combine(temp,"factorio 2.1 mods");
        kit.RememberLaunch(false,61344,mods);
        Check(kit.SelectedModDirectory()==mods && !File.Exists(Path.Combine(kit.Root,"host-start.json")),
            "fresh install-only 2.1 stores a selection before a host is started");
        var selection=kit.PreferredLaunch();
        Check(!selection!.LegacyRcon && selection.ModDirectory==mods,"2.1 shortcut selects native UDP");
        kit.RememberLaunch(true,61344,mods);
        Check(kit.PreferredLaunch() is {LegacyRcon:true},"2.0 selects RCON after 2.1");
        kit.RememberLaunch(false,61344,mods);
        Check(!kit.PreferredLaunch()!.LegacyRcon,"2.1 selects native UDP after 2.0");
    }

    static async Task Install(string temp)
    {
        string source=Directory.CreateDirectory(Path.Combine(temp,"source")).FullName;
        var kit=new Installation(Path.Combine(temp,"kit"));
        string host=Path.Combine(source,"EnemyDirector.Host.dll");
        File.WriteAllText(host,"abc");
        string deps=Path.Combine(source,"EnemyDirector.Host.deps.json");
        string runtimeConfig=Path.Combine(source,"EnemyDirector.Host.runtimeconfig.json");
        File.WriteAllText(deps,"deps fixture");
        File.WriteAllText(runtimeConfig,"runtimeconfig fixture");
        string weights=Path.Combine(source,"d1-2B-Q4_K_M.gguf");
        File.WriteAllText(weights,"fixture d1");
        File.WriteAllText(Path.Combine(source,"Laya-Q8_0.gguf"),"fixture laya");
        string archive=Path.Combine(source,"runtime.zip");
        using(var zip=ZipFile.Open(archive,ZipArchiveMode.Create))
        using(var writer=new StreamWriter(zip.CreateEntry("llama-server.exe").Open()))
            writer.Write("fixture runtime; never executed");
        async Task<Slot> Build(string version)
        {
            File.WriteAllText(weights,version);
            List<Asset> assets=[];
            foreach(string name in new[]{"d1-2B-Q4_K_M.gguf","Laya-Q8_0.gguf","runtime.zip"})
            {
                string path=Path.Combine(source,name);
                assets.Add(new(name,"https://fixture.invalid/",await ArtifactCache.HashAsync(path,default),new FileInfo(path).Length));
            }
            Catalog.Assets=assets.ToArray();
            return await kit.InstallAsync("vulkan",[],host,source,true,null,default);
        }
        var initial=await Build("A");
        var initialDir=Path.Combine(kit.Root,initial.Directory);
        Check(File.Exists(Path.Combine(initialDir,"EnemyDirector.Host.dll")) &&
            File.ReadAllText(Path.Combine(initialDir,"EnemyDirector.Host.deps.json"))=="deps fixture" &&
            File.ReadAllText(Path.Combine(initialDir,"EnemyDirector.Host.runtimeconfig.json"))=="runtimeconfig fixture" &&
            !File.Exists(Path.Combine(initialDir,"EnemyDirector.Host.exe")), "complete framework-dependent host installed");
        File.WriteAllText(runtimeConfig,"unverified configuration");
        try {await Build("A"); throw new Exception("altered source runtimeconfig accepted");} catch(InvalidDataException) {}
        Check(kit.Read()!.Current==initial,"invalid host source changed active slot");
        File.WriteAllText(runtimeConfig,"runtimeconfig fixture");
        File.WriteAllText(Path.Combine(initialDir,"EnemyDirector.Host.deps.json"),"damaged dependency file");
        var a=await Build("A");
        Check(a.Directory!=initial.Directory && File.ReadAllText(Path.Combine(kit.Root,a.Directory,"EnemyDirector.Host.deps.json"))=="deps fixture",
            "damaged managed host metadata repaired");
        Hardware.Device="Vulkan1";
        var again=await Build("A");
        Check(again.Directory==a.Directory && again.Device=="Vulkan1" && kit.Read()!.Current.Device=="Vulkan1","verified device persisted for unchanged installation");
        UpdateChecks.Works(kit,a.Directory);
        var b=await Build("B");
        var c=await Build("C");
        Check(b!=c && kit.Read()!.Previous?.Directory==a.Directory,"two unconfirmed updates retain validated slot");
        Check((await kit.RollbackAsync(default)).Directory==a.Directory,"rollback reaches confirmed version");
        var d=await Build("D");
        string Receipt(Slot slot)=>Path.Combine(kit.Root,slot.Directory,"receipt.json");
        File.WriteAllText(Receipt(d),"{malformed");
        var repaired=await Build("D");
        Check(repaired.Directory!=d.Directory && kit.Read()!.Previous?.Directory==a.Directory,"rebuild malformed receipt from local assets");
        var original=JsonSerializer.Deserialize<Receipt>(File.ReadAllText(Receipt(repaired)))!;
        File.WriteAllText(Receipt(repaired),JsonSerializer.Serialize(original with { Files=original.Files.Where(f=>!f.Name.EndsWith("d1-2B-Q4_K_M.gguf")).ToArray() }));
        File.Delete(Path.Combine(kit.Root,repaired.Directory,"weights","d1-2B-Q4_K_M.gguf"));
        var complete=await Build("D");
        Check(complete.Directory!=repaired.Directory && File.Exists(Path.Combine(kit.Root,complete.Directory,"weights","d1-2B-Q4_K_M.gguf")),"recover even when required file also omitted from receipt");
        // Represent an existing 0.3.4 EXE-based slot, exactly as its on-disk receipt recorded it.
        var oldDir=Path.Combine(kit.Root,complete.Directory);
        var oldReceipt=JsonSerializer.Deserialize<Receipt>(File.ReadAllText(Receipt(complete)))!;
        var oldFiles=oldReceipt.Files.Where(f=>!f.Name.StartsWith("EnemyDirector.Host.",StringComparison.OrdinalIgnoreCase)).ToList();
        foreach(string name in new[]{"EnemyDirector.Host.dll","EnemyDirector.Host.deps.json","EnemyDirector.Host.runtimeconfig.json"})
            File.Delete(Path.Combine(oldDir,name));
        var legacyExe=Path.Combine(oldDir,"EnemyDirector.Host.exe");
        File.WriteAllText(legacyExe,"legacy host fixture");
        oldFiles.Add(new("EnemyDirector.Host.exe",await ArtifactCache.HashAsync(legacyExe,default),new FileInfo(legacyExe).Length));
        File.WriteAllText(Receipt(complete),JsonSerializer.Serialize(new Receipt("legacy-release-key",oldFiles.ToArray())));
        File.WriteAllText(Path.Combine(kit.Root,"active.json"),JsonSerializer.Serialize(new InstallationState(complete,null)));
        var migrated=await Build("D");
        Check(migrated.Directory!=complete.Directory && kit.Read()!.Previous==complete,
            "upgrade retains verified legacy installation for rollback");
        Check(await kit.RollbackAsync(default)==complete,"rollback restores user's verified legacy slot");
        Check(await kit.VerifiedRollbackAsync(default),"Play can reuse a deliberately restored and verified slot");
        using(var state=JsonDocument.Parse(File.ReadAllText(Path.Combine(kit.Root,"active.json"))))
            Check(state.RootElement.TryGetProperty("RolledBack",out var rolledBack) && rolledBack.GetBoolean(),
                "the public Play launcher can distinguish a restored slot from an upgrade candidate");
        var hostLaunch=Installation.SlotProcess(Path.Combine(kit.Root,migrated.Directory),out var hostEntry);
        Check(Path.GetFileName(hostLaunch.FileName)=="dotnet.exe" && File.Exists(hostLaunch.FileName) &&
            hostEntry==Path.Combine(kit.Root,migrated.Directory,"EnemyDirector.Host.dll") &&
            hostLaunch.ArgumentList.Single()==hostEntry,"new host launches pinned slot DLL with the active dotnet runtime");
        var exeLaunch=Installation.SlotProcess(oldDir,out var oldEntry);
        Check(exeLaunch.FileName==legacyExe && oldEntry==legacyExe && exeLaunch.ArgumentList.Count==0,
            "user's existing legacy slot retains its executable entry point");
        File.AppendAllText(Path.Combine(kit.Root,migrated.Directory,"EnemyDirector.Host.runtimeconfig.json"),"damaged");
        try {Installation.SlotProcess(Path.Combine(kit.Root,migrated.Directory),out _); throw new Exception("damaged runtimeconfig used for launching");}
        catch (InvalidDataException) { }
        File.AppendAllText(legacyExe,"damaged");
        Check(!await kit.VerifiedRollbackAsync(default),"Play rejects a damaged explicitly restored executable");

        foreach (var suffix in new[]{"dll","deps.json","runtimeconfig.json"})
            File.WriteAllText(Path.Combine(source,"EnemyDirector.Setup."+suffix),"setup "+suffix);
        string tools=Path.Combine(temp,"shortcut tools");
        string launcher=ManagedApplication.CopySetup(source,tools);
        var toolDir=Path.GetDirectoryName(launcher)!;
        Check(File.Exists(Path.Combine(toolDir,"EnemyDirector.Host.dll")) && Directory.GetFiles(toolDir).Length==6,
            "installed setup and its repair payload survive removal of the extracted ZIP");
        string installedConfig=Path.Combine(toolDir,"EnemyDirector.Setup.runtimeconfig.json");
        File.WriteAllText(installedConfig,"broken");
        Check(ManagedApplication.CopySetup(source,tools)==launcher &&
            File.ReadAllText(installedConfig)=="setup runtimeconfig.json",
            "shortcut repair restores verified setup metadata in the same tool directory");
        var shortcuts=Directory.CreateDirectory(Path.Combine(temp,"isolated shortcuts")).FullName;
        dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell",true)!)!;
        string legacyLink=Path.Combine(shortcuts,"Gegner-KI Modellhost.lnk");
        dynamic owned=shell.CreateShortcut(legacyLink);
        owned.TargetPath=legacyExe;
        owned.WorkingDirectory=kit.Root;
        owned.Save();
        string otherLink=Path.Combine(shortcuts,"Enemy Director model host.lnk");
        dynamic unrelated=shell.CreateShortcut(otherLink);
        unrelated.TargetPath=legacyExe;
        unrelated.WorkingDirectory=temp;
        unrelated.Save();
        byte[] before=File.ReadAllBytes(otherLink);
        kit.UpdateShortcutAt(true,true,shortcuts,source);
        dynamic refreshed=shell.CreateShortcut(legacyLink);
        string args=(string)refreshed.Arguments;
        Check(string.Equals((string)refreshed.TargetPath,hostLaunch.FileName,StringComparison.OrdinalIgnoreCase) &&
            args.EndsWith("EnemyDirector.Setup.dll\" --start-host --root \""+kit.Root+"\" --window") &&
            File.ReadAllBytes(otherLink).SequenceEqual(before),
            "existing autostart link now runs managed setup while preserving other installations");
        // Windows can protect the desktop. The update goes on without the shortcut, but the player hears of it.
        var guarded=Directory.CreateDirectory(Path.Combine(temp,"guarded shortcuts")).FullName;
        string guardedLink=Path.Combine(guarded,"Factorio with Enemy Director.lnk");
        dynamic stale=shell.CreateShortcut(guardedLink);
        stale.TargetPath=legacyExe;
        stale.WorkingDirectory=kit.Root;
        stale.Save();
        File.SetAttributes(guardedLink,FileAttributes.ReadOnly);
        List<string> notices=[];
        kit.RefreshShortcutAt(false,guarded,source,new UpdateChecks.Reports(notices));
        bool refused=false;
        try { kit.UpdateShortcutAt(false,false,guarded,source); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Runtime.InteropServices.COMException) { refused=true; }
        File.SetAttributes(guardedLink,FileAttributes.Normal);
        Check(notices is [{ } notice] && notice.Contains("desktop shortcut"),"a shortcut that cannot be written does not stop the update");
        Check(refused,"a shortcut that the player asked for still fails with its reason");
        kit.RefreshShortcutAt(false,guarded,source,new UpdateChecks.Reports(notices));
        dynamic renewed=shell.CreateShortcut(guardedLink);
        Check(notices.Count==1 && ((string)renewed.Arguments).Contains("--play --root"),"the next run updates it");
        kit.UpdateShortcutAt(false,false,shortcuts,source);
        dynamic desktop=shell.CreateShortcut(Path.Combine(shortcuts,"Factorio with Enemy Director.lnk"));
        Check(((string)desktop.Arguments).Contains("EnemyDirector.Setup.dll\" --play --root"),"desktop launch uses the installed setup DLL");
    }
    // A release that moves to the next CUDA package no longer knows the backend of the slot it replaces.
    static async Task RetiredBackend(string temp)
    {
        string source=Directory.CreateDirectory(Path.Combine(temp,"engine update")).FullName;
        var kit=new Installation(Path.Combine(temp,"engine update kit"));
        string host=Path.Combine(source,"EnemyDirector.Host.dll");
        File.WriteAllText(host,"abc");
        File.WriteAllText(Path.Combine(source,"EnemyDirector.Host.deps.json"),"deps fixture");
        File.WriteAllText(Path.Combine(source,"EnemyDirector.Host.runtimeconfig.json"),"runtimeconfig fixture");
        string[] models=["d1-2B-Q4_K_M.gguf","Laya-Q8_0.gguf"];
        foreach (string name in models) File.WriteAllText(Path.Combine(source,name),"weights "+name);
        string archive=Path.Combine(source,"runtime.zip");
        async Task Release(string backend,string runtime)
        {
            File.Delete(archive);
            using (var zip=ZipFile.Open(archive,ZipArchiveMode.Create))
            using (var writer=new StreamWriter(zip.CreateEntry("llama-server.exe").Open())) writer.Write(runtime);
            Catalog.OnlyBackend=backend;
            Catalog.Assets=[..Catalog.Assets.Where(a=>a.Name.EndsWith(".gguf")),
                new("runtime.zip","https://fixture.invalid/",await ArtifactCache.HashAsync(archive,default),new FileInfo(archive).Length)];
        }
        List<Asset> weights=[];
        foreach (string name in models)
        {
            string path=Path.Combine(source,name);
            weights.Add(new(name,"https://fixture.invalid/",await ArtifactCache.HashAsync(path,default),new FileInfo(path).Length));
        }
        Catalog.Assets=weights.ToArray();
        await Release("cuda-old","old runtime");
        var old=await kit.InstallAsync("cuda-old",[],host,source,true,null,default);
        // From here the weights exist only in the installation. Offline mode fails if setup asks for them again.
        foreach (string name in models) File.Delete(Path.Combine(source,name));
        await Release("cuda-new","new runtime");
        Hardware.BrokenBackend="cuda-new";
        try { await kit.InstallAsync("cuda-new",[],host,source,true,null,default); throw new Exception("activated a runtime that does not start"); }
        catch (BackendUnavailable) { }
        Check(kit.Read()!.Current==old && Directory.GetDirectories(Path.Combine(kit.Root,"bundles")).Length==1,
            "a new runtime that does not start leaves the old slot active and no partial bundle");
        Hardware.BrokenBackend=null;
        var updated=await kit.InstallAsync("cuda-new",[],host,source,true,null,default);
        string bundle=Path.Combine(kit.Root,updated.Directory);
        Check(updated.Backend=="cuda-new" && File.ReadAllText(Path.Combine(bundle,"runtime","llama-server.exe"))=="new runtime" &&
            models.All(name=>File.ReadAllText(Path.Combine(bundle,"weights",name))=="weights "+name),
            "engine update replaces the runtime and keeps the installed weights");
        Check(kit.Read()!.Previous==old,"engine update keeps the slot of the retired backend for rollback");
        Check(await kit.RollbackAsync(default)==old && await kit.VerifiedRollbackAsync(default),"rollback restores the slot of the retired backend");
        Check(await kit.InstallAsync("cuda-new",[],host,source,true,null,default) is {Backend:"cuda-new"} && kit.Read()!.Previous==old,
            "repair after the rollback returns to the present runtime");
        Catalog.OnlyBackend=null;
    }
    static async Task StalledDownload(string temp)
    {
        using var listener=new TcpListener(IPAddress.Loopback,0);
        listener.Start();
        using var stop=new CancellationTokenSource(TimeSpan.FromSeconds(8));
        var data=Encoding.ASCII.GetBytes("abcdef");
        var hash=Convert.ToHexStringLower(SHA256.HashData(data));
        string endpoint=$"http://127.0.0.1:{((IPEndPoint)listener.LocalEndpoint).Port}/fixture";
        string path=Path.Combine(temp,"stalled");
        using var client=new HttpClient{Timeout=Timeout.InfiniteTimeSpan};
        var a=new Asset("fixture",endpoint,hash,data.Length);
        var cache=new ArtifactCache(path,client,TimeSpan.FromMilliseconds(200));
        async Task Feed(bool resume)
        {
            using var connection=await listener.AcceptTcpClientAsync(stop.Token);
            var stream=connection.GetStream();
            using var reader=new StreamReader(stream,leaveOpen:true);
            string? line; bool range=false;
            while((line=await reader.ReadLineAsync(stop.Token)) is {Length:>0}) if (line=="Range: bytes=3-") range=true;
            Check(range==resume,"resumption requested correct byte range");
            string text=resume ? "206 Partial Content\r\nContent-Range: bytes 3-5/6\r\nContent-Length: 3" : "200 OK\r\nContent-Length: 6";
            await stream.WriteAsync(Encoding.ASCII.GetBytes("HTTP/1.1 "+text+"\r\nETag: \"same\"\r\nConnection: close\r\n\r\n"+(resume ? "def" : "abc")),stop.Token);
            if(!resume) await Task.Delay(650,stop.Token);
        }
        // A server that takes the request and never answers.
        var silent=listener.AcceptTcpClientAsync(stop.Token);
        try {await cache.EnsureAsync(a,null,false,null,stop.Token); throw new Exception("a silent server delivered a file");}
        catch(TimeoutException e) {Check(e.Message.StartsWith("Download stalled for fixture"),"a server that never answers is named");}
        (await silent).Dispose();
        var first=Feed(false);
        bool timeout=false;
        try {await cache.EnsureAsync(a,null,false,null,stop.Token);}
        catch(TimeoutException) {timeout=true;}
        Check(timeout && new FileInfo(Path.Combine(path,hash+".part")).Length==3,"bounded stall keeps received bytes");
        await first;
        var second=Feed(true);
        string final=await cache.EnsureAsync(a,null,false,null,stop.Token);
        await second;
        Check(File.ReadAllBytes(final).SequenceEqual(data),"resumed pinned contents");
    }
}
