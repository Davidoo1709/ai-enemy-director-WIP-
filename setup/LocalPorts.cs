using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace EnemyDirector.Setup;

// The local ports of the host and the game lie in the range that Windows hands out itself. So another program can hold
// one of them, and Hyper-V, WSL and Docker reserve blocks there. Without a check the player would only see that the game
// waits for the host.
internal static class LocalPorts
{
    internal const int Host = 61344, Game = 61345;

    // The host binds its port for itself alone.
    internal static void RequireHost(int port) => Require(port,ProtocolType.Udp,"the model host",exclusive:true);

    // Factorio opens the second port only for a series that gets its replies over the local console.
    internal static void RequireGame(bool console, int udp = Game, int tcp = LocalGameLink.Port)
    {
        Require(udp,ProtocolType.Udp,"Factorio",exclusive:false);
        if (console) Require(tcp,ProtocolType.Tcp,"Factorio",exclusive:false);
    }

    private static void Require(int port, ProtocolType protocol, string owner, bool exclusive)
    {
        using var socket = new Socket(AddressFamily.InterNetwork,protocol==ProtocolType.Udp ? SocketType.Dgram : SocketType.Stream,protocol);
        socket.ExclusiveAddressUse = exclusive;
        try { socket.Bind(new IPEndPoint(IPAddress.Loopback,port)); }
        catch (SocketException e) { throw new IOException(Refusal(port,protocol,owner,e.SocketErrorCode==SocketError.AccessDenied && !Held(port,protocol)),e); }
    }

    // Windows denies access to a reserved port, and also to one that a program holds for itself alone.
    private static bool Held(int port, ProtocolType protocol)
    {
        var network = IPGlobalProperties.GetIPGlobalProperties();
        return (protocol==ProtocolType.Udp ? network.GetActiveUdpListeners() :
            network.GetActiveTcpListeners().Concat(network.GetActiveTcpConnections().Select(c=>c.LocalEndPoint))).Any(e=>e.Port==port);
    }

    internal static string Refusal(int port, ProtocolType protocol, string owner, bool reserved)
    {
        string name = protocol==ProtocolType.Udp ? "UDP" : "TCP";
        if (!reserved) return $"{name} port {port}, which {owner} needs, is in use by another program, for example by a second host or game. Close it and start again.";
        // A reservation of the player's own keeps the others away, and a program may still open the port by its number.
        var (first,count) = protocol==ProtocolType.Udp && port is Host or Game ? (Host,2) : (port,1);
        return $"Windows has reserved {name} port {port}, which {owner} needs, for something else. Restart Windows, then run this command once as administrator: " +
            $"netsh int ipv4 add excludedportrange protocol={name.ToLowerInvariant()} startport={first} numberofports={count}";
    }
}
