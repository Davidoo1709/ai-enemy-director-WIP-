using System.Diagnostics;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.Json;
using EnemyDirector.Setup;

// What a player reads when something fails, on the ways a player uses: the launcher script, the setup window and a
// shortcut. The launcher is the shipped one beside the built setup. Every folder it is given is a temporary one, and no
// case here reaches a download, a model or Steam.
static class LauncherChecks
{
    const string Mod = "factorio-enemy-director_0.1.21.zip";
    static readonly string Package = AppContext.BaseDirectory;
    static readonly string[] HostFiles = ["EnemyDirector.Host.dll", "EnemyDirector.Host.deps.json", "EnemyDirector.Host.runtimeconfig.json"];

    static void Check(bool ok, string why) { if (!ok) throw new Exception(why); }

    static (int Code, string Output, string Error) Launch(string root, string mods, params string[] arguments)
    {
        var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe"))
        { UseShellExecute=false, CreateNoWindow=true, RedirectStandardOutput=true, RedirectStandardError=true };
        foreach (string argument in (string[])["-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File",Path.Combine(Package,"Install-and-Play.ps1"),
            "-HostDirectory",root,"-ModDirectory",mods,..arguments]) info.ArgumentList.Add(argument);
        using var process = Process.Start(info)!;
        var output = process.StandardOutput.ReadToEndAsync();
        string error = process.StandardError.ReadToEnd();
        process.WaitForExit();
        return (process.ExitCode, output.Result.Trim(), error.Trim());
    }

    static void WriteManifest(string hash, string? series, string? minimum) => File.WriteAllText(Path.Combine(Package,"Package.json"),
        JsonSerializer.Serialize(new { modFile=Mod, modSha256=hash, factorioSeries=series, minimumFactorio=minimum }));

    static async Task WritePackage(string series, string minimum)
    {
        string game = Path.Combine(Package,Mod);
        File.Delete(game);
        using (var zip = ZipFile.Open(game,ZipArchiveMode.Create))
        using (var writer = new StreamWriter(zip.CreateEntry("factorio-enemy-director_0.1.21/info.json").Open()))
            writer.Write(JsonSerializer.Serialize(new { name="factorio-enemy-director", version="0.1.21", factorio_version=series }));
        WriteManifest(await ArtifactCache.HashAsync(game,default),series,minimum);
    }

    public static async Task RunAsync(string scratch)
    {
        // The launcher starts setup with the runtime of this check, and Windows PowerShell must not find the modules of a newer one.
        Environment.SetEnvironmentVariable("DOTNET_ROOT_X64", Path.GetFullPath(Path.Combine(RuntimeEnvironment.GetRuntimeDirectory(),"..","..","..")));
        Environment.SetEnvironmentVariable("PSModulePath", null);
        var install = new Installation(Directory.CreateDirectory(Path.Combine(scratch,"launcher kit")).FullName);
        string mods = Directory.CreateDirectory(Path.Combine(scratch,"launcher mods")).FullName;
        string reason = Path.Combine(install.Data,"last-error.txt");
        try
        {
            foreach (string name in HostFiles) File.WriteAllText(Path.Combine(Package,name),"fixture");
            await WritePackage("2.1","2.1.25");

            var stopped = Launch(install.Root,mods,"-Action","Stop");
            Check(stopped is (0,"The model host is already stopped.",""),"the launcher shows the result of Stop: "+stopped);

            // The active host is the one of this package, so Play starts it at once and finds it damaged.
            string slot = Directory.CreateDirectory(Path.Combine(install.Root,"bundles","fixture")).FullName;
            foreach (string name in HostFiles) File.Copy(Path.Combine(Package,name),Path.Combine(slot,name));
            File.WriteAllText(Path.Combine(install.Root,"active.json"),
                JsonSerializer.Serialize(new InstallationState(new("bundles/fixture","cpu","cpu"),null)));
            var damaged = Launch(install.Root,mods,"-Action","Play","-HostOnly","-GameVersion","2.1.28","-AcceptProjectNotice");
            const string damage = "Invalid host receipt. Run setup to repair this installation.";
            Check(damaged.Code==1 && damaged.Error==damage && File.ReadAllText(reason)==damage,"a failed start of the host says why: "+damaged);
            File.WriteAllText(reason,"an older failure");
            Check(Launch(install.Root,mods,"-Action","Stop").Code==0 && !File.Exists(reason),"the reason of an earlier run is gone");

            // The shortcut gets its transport from here: the console for 2.0, UDP for every version that the 2.1 package takes.
            foreach (var (series,oldest) in ((string,string)[])[("2.0","2.0.77"),("2.1","2.1.25")])
            {
                await WritePackage(series,oldest);
                string folder = Path.Combine(mods,series);
                var remembered = Launch(install.Root,folder,"-Action","Play","-InstallOnly","-HostOnly","-GameVersion",oldest);
                using var preference = JsonDocument.Parse(File.ReadAllText(Path.Combine(install.Root,"host-preference.json")));
                Check(remembered.Code==0 && preference.RootElement.GetProperty("LegacyRcon").GetBoolean()==(series=="2.0") &&
                    preference.RootElement.GetProperty("ModDirectory").GetString()==folder,"the transport of "+oldest+": "+remembered);
            }

            // This setup was built without the checksums of a host, so it refuses before it downloads anything.
            var refused = Launch(install.Root,Path.Combine(mods,"2.1"),"-Action","Install","-HostOnly","-GameVersion","2.1.28","-Backend","cpu");
            const string unpinned = "The host checksums are missing. Build setup with Build-Windows.ps1.";
            Check(refused.Code==1 && refused.Error==unpinned && File.ReadAllText(reason)==unpinned,"a failed installation says why: "+refused);

            // The window shows what the launcher says, without the script and line that PowerShell adds to an error.
            WriteManifest(new string('0',64),null,null);
            string? shown = Window(install);
            Check(shown=="The mod ZIP failed its SHA-256 checksum.","the window shows the reason: "+shown);
        }
        finally { foreach (string name in (string[])[Mod,"Package.json",..HostFiles]) File.Delete(Path.Combine(Package,name)); }
        Shortcut(install,reason);
    }

    static string? Window(Installation install)
    {
        string? shown = null;
        var window = new Thread(() =>
        {
            var type = typeof(Installation).Assembly.GetType("EnemyDirector.Setup.SetupForm",true)!;
            using var form = (System.Windows.Forms.Form)Activator.CreateInstance(type,install)!;
            var setup = type.GetMethod("InstallGameAndHost",BindingFlags.NonPublic|BindingFlags.Instance)!;
            // Not on this thread, whose message loop does not run.
            shown = Task.Run(async () =>
            {
                try { await (Task)setup.Invoke(form,["cpu",new Progress<string>(),CancellationToken.None])!; return null; }
                catch (IOException e) { return e.Message; }
            }).Result;
        });
        window.SetApartmentState(ApartmentState.STA); window.Start(); window.Join();
        return shown;
    }

    // A shortcut starts setup minimized, so a failure needs a message box.
    static void Shortcut(Installation install, string reason)
    {
        List<string> boxes = [];
        int Run(params string[] arguments) => (int)typeof(Installation).Assembly.GetType("EnemyDirector.Setup.Program",true)!
            .GetMethod("Run",BindingFlags.NonPublic|BindingFlags.Static)!.Invoke(null,[arguments,(Action<string>)boxes.Add])!;
        File.Delete(Path.Combine(install.Root,"active.json"));
        const string missing = "Run setup to install the model host first.";
        Check(Run("--start-host","--root",install.Root)==1 && boxes.Count==0 && File.ReadAllText(reason)==missing,"the launcher's call opens no box");
        Check(Run("--start-host","--root",install.Root,"--window")==1 && boxes.SequenceEqual([missing]),"a shortcut shows why the host did not start");
        boxes.Clear();
        File.Delete(Path.Combine(install.Data,"acknowledged-host-notices.txt"));
        Check(Run("--start-host","--root",install.Root,"--window")==2 && boxes is [{ } notice] && notice.Contains("Host-notice.txt"),
            "a shortcut says that the notice is not acknowledged");
    }
}
