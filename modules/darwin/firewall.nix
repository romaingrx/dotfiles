# Close inbound ports on untrusted networks.
#
# Application firewall on, stealth mode on (no reply to pings or probes of
# closed ports). Built-in signed services stay allowed, so Remote Login keeps
# working over Tailscale. Downloaded apps are no longer allowed automatically:
# macOS asks once per app before it can accept connections.
{
  networking.applicationFirewall = {
    enable = true;
    enableStealthMode = true;
    allowSigned = true;
    allowSignedApp = false;
  };
}
