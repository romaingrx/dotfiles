# Sets the default browser and the default app of each file extension, from
# lib/apps.
# nix-darwin copies its apps with the store's fixed timestamps, so
# LaunchServices does not see a changed Info.plist until each app is
# registered again. The handlers can need the types an app declares, so they
# come after.
{
  home-manager.sharedModules = [
    (
      { lib, pkgs, ... }:
      let
        inherit (import ../../lib/apps) browser catalog extensions;
        duti = lib.getExe pkgs.duti;
        lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister";
        setHandler = extension: name: ''
          run ${duti} -s ${catalog.${name}.bundleId} .${extension} all ||
            warnEcho "${name} is not the default app for .${extension}"
        '';
        # macOS asks to confirm a new default browser, so only set it when it
        # changed. duti cannot read a URL scheme's handler; AppKit can.
        currentBrowser = ''
          /usr/bin/osascript -l JavaScript -e 'ObjC.import("AppKit");
            $.NSBundle.bundleWithURL($.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL(
              $.NSURL.URLWithString("https://example.com"))).bundleIdentifier.js' 2>/dev/null
        '';
        setBrowser = scheme: ''
          run ${duti} -s ${browser.darwin.bundleId} ${scheme} ||
            warnEcho "${browser.darwin.bundleId} is not the default browser for ${scheme}"
        '';
      in
      {
        home.activation.defaultApps = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          for app in "/Applications/Nix Apps/"*.app "$HOME/Applications/Home Manager Apps/"*.app; do
            run ${lsregister} -f "$app" || warnEcho "$app is not registered"
          done
          if [ "$(${currentBrowser})" != ${browser.darwin.bundleId} ]; then
            ${lib.concatMapStrings setBrowser [
              "http"
              "https"
            ]}
          fi
          ${lib.concatMapAttrsStringSep "" setHandler extensions}
        '';
      }
    )
  ];
}
