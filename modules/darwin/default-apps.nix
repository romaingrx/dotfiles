# Sets the default app of each file extension in lib/apps/extensions.nix.
# nix-darwin copies its apps with the store's fixed timestamps, so
# LaunchServices does not see a changed Info.plist until each app is
# registered again. The handlers can need the types an app declares, so they
# come after.
{
  home-manager.sharedModules = [
    (
      { lib, pkgs, ... }:
      let
        inherit (import ../../lib/apps) catalog extensions;
        lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister";
        setHandler = extension: name: ''
          run ${lib.getExe pkgs.duti} -s ${catalog.${name}.bundleId} .${extension} all ||
            warnEcho "${name} is not the default app for .${extension}"
        '';
      in
      {
        home.activation.defaultApps = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          for app in "/Applications/Nix Apps/"*.app; do
            run ${lsregister} -f "$app" || warnEcho "$app is not registered"
          done
          ${lib.concatMapAttrsStringSep "" setHandler extensions}
        '';
      }
    )
  ];
}
