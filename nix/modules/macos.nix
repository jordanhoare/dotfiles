{
  pkgs,
  lib,
  username,
  firstName,
  ...
}:

{
  # Homebrew handles macOS GUI apps that nixpkgs cannot build for darwin.
  # cleanup = "zap" makes this list authoritative - any unlisted cask is removed on rebuild.
  homebrew = {
    enable = true;
    onActivation = {
      # Cask definitions come from the live JSON API on every activation, so
      # pinning brew itself does not pin what gets installed - it just lets the
      # binary drift behind the metadata until a cask uses a DSL method the old
      # brew lacks, and bundle dies.
      autoUpdate = true;
      upgrade = true;
      cleanup = "zap";
    };
    casks = [
      "bitwarden"
      "docker-desktop"
      "ghostty"
      "protonvpn"
      "proton-mail"
      "proton-drive"
      "proton-pass"
      "nikitabobko/tap/aerospace"
      "obsidian"
      "zed"
      "vlc"
    ];
  };

  # Casks link their clis here (zed), and no shell startup file adds it.
  # Last on PATH, so a brew binary never shadows a Nix or system one.
  environment.systemPath = lib.mkAfter [ "/opt/homebrew/bin" ];

  # Nix is installed and managed by Determinate (its own daemon), which conflicts
  # with nix-darwin's native Nix management. Hand control to Determinate.
  nix.enable = false;

  nixpkgs.config.allowUnfree = true;

  system.primaryUser = username;

  # Touch ID for sudo - declarative replacement for the /etc/pam.d/sudo hack.
  security.pam.services.sudo_local.touchIdAuth = true;

  users.users.${username} = {
    name = username;
    home = "/Users/${username}";
  };

  system.defaults = {
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      AppleICUForce24HourTime = true;
      "com.apple.swipescrolldirection" = false;
      KeyRepeat = 2;
      InitialKeyRepeat = 15;
    };

    dock = {
      autohide = true;
      autohide-delay = 0.0;
      autohide-time-modifier = 0.4;
      tilesize = 48;
      orientation = "bottom";
      mineffect = "scale";
      show-recents = false;
      mru-spaces = false;
      # Authoritative: an app pinned by hand is unpinned on the next apply.
      # Finder is always first and cannot be listed.
      persistent-apps = [
        "/Applications/Ghostty.app"
        "/Applications/Proton Mail.app"
        "/Applications/Proton Drive.app"
        "/Applications/Proton Pass.app"
        "/Applications/ProtonVPN.app"
        "/Applications/Obsidian.app"
        "/Applications/Zed.app"
        "/Users/${username}/Applications/Firefox.app"
        "/Applications/Bitwarden.app"
      ];
    };

    finder = {
      AppleShowAllExtensions = true;
      ShowPathbar = true;
      ShowStatusBar = true;
      FXEnableExtensionChangeWarning = false;
      FXDefaultSearchScope = "SCcf";
    };

    screencapture = {
      location = "~/Pictures/Screenshots";
      type = "png";
      disable-shadow = true;
    };

    spaces.spans-displays = false;

    # Re-asserted on every activation because macOS upgrades flip these back.
    CustomUserPreferences = {
      "com.apple.assistant.support" = {
        "Assistant Enabled" = false;
        "Dictation Enabled" = false;
        "Search Queries Data Sharing Status" = 2;
      };
      "com.apple.Siri" = {
        StatusMenuVisible = false;
        UserHasDeclinedEnable = true;
      };
      "com.apple.controlcenter" = {
        "NSStatusItem Visible Siri" = false;
      };
      "com.apple.CloudSubscriptionFeatures.optIn" = {
        device_OnTopic = false;
      };
      "com.apple.HIToolbox" = {
        AppleDictationAutoEnable = 0;
      };
      "com.apple.lookup.shared" = {
        LookupSuggestionsDisabled = true;
      };
      "com.apple.suggestions" = {
        SuggestionsAppLibraryEnabled = false;
      };
      "com.apple.SubmitDiagInfo" = {
        AutoSubmit = false;
        AutoSubmitVersion = 4;
      };

      # VLC: no recent-document persistence, no online metadata fetch, no
      # auto-update pings, skip the first-run metadata prompt.
      "org.videolan.vlc" = {
        NSRecentDocumentsLimit = 0;
        recentlyPlayedMedia = { };
        recentlyPlayedMediaList = { };
        SUEnableAutomaticChecks = false;
        MetadataNetworkAccess = false;
        OldPrefsVersion = 4;
      };

      # Default-app bindings, written to the LaunchServices preferences. macOS can
      # overwrite these with its own state, so setDefaultMailApp also sets mailto
      # through the API.
      "com.apple.LaunchServices/com.apple.launchservices.secure" = {
        LSHandlers =
          let
            scheme = app: name: { LSHandlerURLScheme = name; LSHandlerRoleAll = app; };
            content = app: name: { LSHandlerContentType = name; LSHandlerRoleAll = app; };
          in
          map (scheme "org.nixos.firefox") [ "http" "https" ]
          ++ [ (scheme "ch.protonmail.desktop" "mailto") ]
          ++ map (content "org.nixos.firefox") [ "public.html" "com.adobe.pdf" ]
          ++ map (content "md.obsidian") [ "net.daringfireball.markdown" ]
          ++ map (content "dev.zed.Zed") [
            "public.python-script"
            "public.shell-script"
            "public.json"
            "public.yaml"
            "org.tomlang.toml"
          ]
          ++ map (content "org.videolan.vlc") [
            "public.movie"
            "public.audio"
            "public.mp4"
            "public.mpeg-4"
            "public.mp3"
            "com.microsoft.waveform-audio"
          ];
      };
    };
  };

  launchd.user.agents.aerospace.serviceConfig = {
    ProgramArguments = [ "/usr/bin/open" "-g" "-a" "/Applications/AeroSpace.app" ];
    RunAtLoad = true;
  };

  # -g and -j open each app in the background and hidden at login.
  launchd.user.agents.proton-apps.serviceConfig = {
    ProgramArguments = [
      "/bin/sh"
      "-c"
      ''for app in "Proton Mail" "Proton Drive" "Proton Pass"; do /usr/bin/open -gj -a "/Applications/$app.app"; done''
    ];
    RunAtLoad = true;
  };

  # The apps show their windows at login even when opened hidden, so this hides
  # each one once, when its first window appears. It gives up after a minute.
  launchd.user.agents.hide-login-apps.serviceConfig = {
    ProgramArguments = [
      "/usr/bin/osascript"
      "-l"
      "JavaScript"
      "-e"
      ''
        ObjC.import("AppKit");
        ObjC.import("CoreGraphics");
        const started = Date.now();
        let pending = [
          "com.bitwarden.desktop",
          "ch.protonmail.desktop",
          "ch.protonmail.drive",
          "me.proton.pass.electron",
          "ch.protonvpn.mac",
        ];
        while (pending.length && Date.now() - started < 60000) {
          const windows = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(1, 0))) || [];
          const visible = new Set(windows.filter(w => w.kCGWindowLayer === 0).map(w => w.kCGWindowOwnerPID));
          pending = pending.filter(id => {
            const app = $.NSRunningApplication.runningApplicationsWithBundleIdentifier(id).js[0];
            if (!app || !visible.has(app.processIdentifier)) return true;
            const launched = app.launchDate.isNil() ? started : app.launchDate.timeIntervalSince1970 * 1000;
            // Leaves apps alone when an apply, not a login, starts this agent.
            if (started - launched < 120000) app.hide;
            return false;
          });
          $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.25));
        }
      ''
    ];
    RunAtLoad = true;
  };

  # Weekly Nix garbage collection. Determinate owns /etc/nix/nix.conf so
  # min-free/max-free auto-gc gets clobbered on its updates; a launchd job is
  # the predictable path. 7 days is enough rollback headroom since flake.lock
  # is committed and any older state is reachable from git.
  launchd.user.agents.nix-gc = {
    command = "/nix/var/nix/profiles/default/bin/nix-collect-garbage --delete-older-than 7d";
    serviceConfig = {
      StartCalendarInterval = [
        {
          Weekday = 0;
          Hour = 3;
          Minute = 0;
        }
      ];
      StandardOutPath = "/tmp/nix-gc.log";
      StandardErrorPath = "/tmp/nix-gc.log";
    };
  };

  system.stateVersion = 5;

  home-manager.users.${username} = {
    home.packages = [ pkgs.defaultbrowser ];

    home.file = {
      ".config/ghostty/config".source = ../../config/ghostty/config;
      ".config/aerospace/aerospace.toml".source = ../../config/aerospace/aerospace.toml;
      "Library/Preferences/org.videolan.vlc/vlcrc".source = ../../config/vlc/vlcrc;
      ".config/firefox/newtab.html".text = lib.replaceStrings [ "__NAME__" ] [ firstName ] (
        builtins.readFile ../../config/firefox/newtab.html
      );
    };

    # Copy home-manager .app bundles to ~/Applications after linkGeneration creates
    # the "Home Manager Apps" directory. Must run after linkGeneration, not just
    # writeBoundary, otherwise the source directory does not exist yet.
    home.activation.linkApps = {
      after = [ "linkGeneration" ];
      before = [ ];
      data = ''
        src="$HOME/Applications/Home Manager Apps"
        dst="$HOME/Applications"
        if [[ -d "$src" ]]; then
          find -L "$src" -maxdepth 1 -name "*.app" | while IFS= read -r app; do
            name=$(basename "$app")
            $DRY_RUN_CMD chmod -R u+w "$dst/$name" 2>/dev/null || true
            $DRY_RUN_CMD rm -rf "$dst/$name"
            $DRY_RUN_CMD cp -RL "$app" "$dst/$name"
          done
        fi
      '';
    };

    # Prune Homebrew's download cache (bottles, cask installers). nix-darwin's
    # `cleanup = "zap"` removes untracked casks but leaves the download cache
    # untouched, which grows to multiple GB over time.
    home.activation.brewPruneCache = {
      after = [ "linkApps" ];
      before = [ ];
      data = ''
        if [[ -x /opt/homebrew/bin/brew ]]; then
          $DRY_RUN_CMD /opt/homebrew/bin/brew cleanup -s --prune=all 2>/dev/null || true
        fi
      '';
    };

    # Strip the macOS quarantine xattr off Homebrew-cask apps so they don't
    # show "downloaded from the internet" Gatekeeper prompts on first launch.
    home.activation.dequarantineCasks = {
      after = [ "linkApps" ];
      before = [ ];
      data = ''
        for app in Bitwarden.app VLC.app Obsidian.app "Zed.app" Ghostty.app ProtonVPN.app "Proton Mail.app" "Proton Drive.app" "Proton Pass.app"; do
          if [[ -e "/Applications/$app" ]]; then
            $DRY_RUN_CMD /usr/bin/xattr -dr com.apple.quarantine "/Applications/$app" 2>/dev/null || true
          fi
        done
      '';
    };

    # Re-register the app folders so the LSHandlers written by setDarwinDefaults
    # take effect before next login. Never -kill: wiping the database also drops
    # System Settings panes and Control Center extensions until they re-register.
    home.activation.refreshLaunchServices = {
      after = [
        "setDarwinDefaults"
        "linkApps"
      ];
      before = [ ];
      data = ''
        $DRY_RUN_CMD /System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister \
          -f -R /Applications "$HOME/Applications" 2>/dev/null || true
      '';
    };

    # Runs after refreshLaunchServices so Proton Mail is registered by then.
    home.activation.setDefaultMailApp = {
      after = [ "refreshLaunchServices" ];
      before = [ ];
      data = ''
        if [[ -e "/Applications/Proton Mail.app" ]]; then
          status=$($DRY_RUN_CMD /usr/bin/osascript -l JavaScript -e '
            ObjC.import("CoreServices");
            ObjC.bindFunction("LSSetDefaultHandlerForURLScheme", ["int", ["id", "id"]]);
            $.LSSetDefaultHandlerForURLScheme($("mailto"), $("ch.protonmail.desktop"));
          ' 2>&1) || true
          if [[ -z "''${DRY_RUN_CMD:-}" && "$status" != "0" ]]; then
            echo "warning: could not make Proton Mail the default mail app: $status" >&2
          fi
        fi
      '';
    };

    # macOS UI-gates default browser changes for anti-hijack reasons. The CLI
    # triggers a one-time system confirmation dialog; subsequent runs are a no-op
    # if Firefox is already default.
    home.activation.setDefaultBrowser = ''
      if [[ -x "${pkgs.defaultbrowser}/bin/defaultbrowser" ]]; then
        current=$(${pkgs.defaultbrowser}/bin/defaultbrowser 2>/dev/null | ${pkgs.gawk}/bin/awk '/^\* / {print $2}')
        if [[ "$current" != "firefox" ]]; then
          $DRY_RUN_CMD ${pkgs.defaultbrowser}/bin/defaultbrowser firefox 2>/dev/null || true
        fi
      fi
    '';

    # macOS loads the wallpaper at login, before the encrypted /nix volume mounts,
    # so it must point at a copy outside the store. The store hash in the copy's
    # name makes macOS reload the image when it changes.
    # First run from a bare Ghostty window triggers a one-time TCC prompt;
    # after that it works from tmux or anywhere else under Ghostty.
    home.activation.setWallpaper = {
      after = [ "writeBoundary" ];
      before = [ ];
      data = ''
        wallpaper_source="${../../config/wallpapers/wallpaper.jpg}"
        wallpaper_copy="$HOME/Library/Application Support/dotfiles/$(basename "$wallpaper_source")"
        run install -D -m 644 "$wallpaper_source" "$wallpaper_copy" \
          && run /usr/bin/osascript -e "tell application \"System Events\" to tell every desktop to set picture to POSIX file \"$wallpaper_copy\"" \
          || warnEcho "setWallpaper: could not set the wallpaper"
      '';
    };
  };
}
