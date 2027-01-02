///|
fn auto_target() -> String {
  match platform_name() {
    "linux" => "fcitx5"
    "macos" => "macos"
    "windows" => "windows"
    _ => "fcitx5"
  }
}

///|
fn ibus_component_xml(manifest : Manifest) -> String {
  let binary = "ime-mbt-" + manifest.id
  let name = xml_escape(manifest.name)
  let description = xml_escape(manifest.description)
  let id = xml_escape(manifest.id)
  let version = xml_escape(manifest.version)
  let language = xml_escape(manifest.language)
  let binary_xml = xml_escape(binary)
  [
    "<?xml version=\"1.0\" encoding=\"utf-8\"?>",
    "<component>",
    "  <name>\{name}</name>",
    "  <description>\{description}</description>",
    "  <exec>\{binary_xml} --ibus</exec>",
    "  <version>\{version}</version>",
    "  <author>f4ah6o</author>",
    "  <license>MIT OR Apache-2.0</license>",
    "  <homepage>https://github.com/f4ah6o/IME.mbt</homepage>",
    "  <textdomain>\{binary_xml}</textdomain>",
    "  <input-method>",
    "    <name>\{id}</name>",
    "    <language>\{language}</language>",
    "    <layout>us</layout>",
    "    <longname>\{name}</longname>",
    "    <description>\{description}</description>",
    "    <rank>1</rank>",
    "  </input-method>",
    "</component>",
    "",
  ].join("\n")
}

///|
fn fcitx5_addon_conf(manifest : Manifest) -> String {
  // Fcitx5 appends FCITX_LIBRARY_SUFFIX (.so) to Library names, so the value
  // must be the library base name without the suffix.
  let lib = "libime_mbt_" + manifest.id.replace_all(old="-", new="_")
  [
    "[Addon]",
    "Name=\{manifest.name}",
    "Category=InputMethod",
    "Comment=\{manifest.description}",
    "Library=\{lib}",
    "Type=SharedLibrary",
    "Version=\{manifest.version}",
    "Configurable=False",
    "",
  ].join("\n")
}

///|
fn fcitx5_inputmethod_conf(manifest : Manifest) -> String {
  [
    "[InputMethod]",
    "Name=\{manifest.id}",
    "Icon=input-keyboard",
    "Label=Mbt",
    "LangCode=\{manifest.language}",
    "Addon=\{manifest.id}",
    "Configurable=False",
    "",
  ].join("\n")
}

///|
fn macos_info_plist(manifest : Manifest) -> String {
  let bundle_id = xml_escape(manifest.bundle_id)
  let name = xml_escape(manifest.name)
  let version = xml_escape(manifest.version)
  let language = xml_escape(manifest.language)
  let worker_cmd = xml_escape(manifest.worker_cmd)
  [
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
    "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">",
    "<plist version=\"1.0\">",
    "<dict>",
    "  <key>CFBundleIdentifier</key><string>\{bundle_id}</string>",
    "  <key>CFBundleName</key><string>\{name}</string>",
    "  <key>CFBundleDisplayName</key><string>\{name}</string>",
    "  <key>CFBundleExecutable</key><string>\{name}</string>",
    "  <key>CFBundleVersion</key><string>\{version}</string>",
    "  <key>CFBundleShortVersionString</key><string>\{version}</string>",
    "  <key>CFBundlePackageType</key><string>APPL</string>",
    "  <key>LSBackgroundOnly</key><true/>",
    "  <key>InputMethodConnectionName</key><string>\{bundle_id}.Connection</string>",
    "  <key>InputMethodServerControllerClass</key><string>ImeMbtController</string>",
    "  <key>IMEWorkerCommand</key><string>\{worker_cmd}</string>",
    "  <key>TISInputSourceID</key><string>\{bundle_id}</string>",
    "  <key>TISIntendedLanguage</key><string>\{language}</string>",
    "  <key>ComponentInputModeDict</key>",
    "  <dict>",
    "    <key>tsInputModeListKey</key>",
    "    <dict>",
    "      <key>com.f4ah6o.ime.mbt.mode</key>",
    "      <dict>",
    "        <key>TISInputSourceID</key><string>\{bundle_id}.mode</string>",
    "        <key>TISInputModeClass</key><string>ImeMbtController</string>",
    "        <key>TISInputModeLanguage</key><string>\{language}</string>",
    "      </dict>",
    "    </dict>",
    "  </dict>",
    "</dict>",
    "</plist>",
    "",
  ].join("\n")
}

///|
fn windows_install_ps1(manifest : Manifest) -> String {
  [
    "# Install the ime.mbt TSF input method. Run from an elevated PowerShell.",
    "$ErrorActionPreference = 'Stop'",
    "$here = Split-Path -Parent $MyInvocation.MyCommand.Path",
    "$target = Join-Path $env:LOCALAPPDATA 'ime.mbt\\\{manifest.id}'",
    "New-Item -ItemType Directory -Force -Path $target | Out-Null",
    "$dll = Get-ChildItem -Path $here -Filter '*tsf*.dll' | Select-Object -First 1",
    "if (-not $dll) { throw 'TSF DLL not found in package directory' }",
    "Copy-Item $dll.FullName (Join-Path $target $dll.Name) -Force",
    "$installed = Join-Path $target $dll.Name",
    "regsvr32 /s $installed",
    "Write-Host 'Registered \{manifest.name} (\{manifest.tsf_clsid})'",
    "Write-Host 'Switch input method with Win+Space, then test in Notepad.'",
    "",
  ].join("\n")
}

///|
fn linux_install_script(manifest : Manifest) -> String {
  let so_name = "libime_mbt_" +
    manifest.id.replace_all(old="-", new="_") +
    ".so"
  [
    "#!/bin/sh",
    "set -eu",
    "HERE=$(CDPATH= cd -- \"$(dirname -- \"$0\")\" && pwd)",
    "ADDON_DIR=\"${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/addon\"",
    "IM_DIR=\"${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/inputmethod\"",
    "SO_DIR=\"$HOME/.local/lib/fcitx5\"",
    "IBUS_DIR=\"${XDG_DATA_HOME:-$HOME/.local/share}/ibus/component\"",
    "mkdir -p \"$ADDON_DIR\" \"$IM_DIR\" \"$SO_DIR\" \"$IBUS_DIR\"",
    "cp \"$HERE/share/fcitx5/addon/\{manifest.id}.conf\" \"$ADDON_DIR/\"",
    "cp \"$HERE/share/fcitx5/inputmethod/\{manifest.id}.conf\" \"$IM_DIR/\"",
    "if [ -f \"$HERE/lib/\{so_name}\" ]; then cp \"$HERE/lib/\{so_name}\" \"$SO_DIR/\"; fi",
    "cp \"$HERE/share/ibus/component/\{manifest.id}.xml\" \"$IBUS_DIR/\"",
    "echo 'Installed \{manifest.name}. Restart Fcitx5/IBus and add it in the input method settings.'",
    "",
  ].join("\n")
}

///|
/// `ime install [--target auto|fcitx5|ibus|wayland|macos|windows] [--dry-run] [--project DIR]`
pub fn cmd_install(args : Array[String]) -> Int32 {
  let mut target = "auto"
  let mut dry_run = false
  let mut project = "."
  let mut i = 0
  while i < args.length() {
    match args[i] {
      "--target" =>
        if i + 1 < args.length() {
          target = args[i + 1]
          i = i + 1
        }
      "--dry-run" => dry_run = true
      "--project" =>
        if i + 1 < args.length() {
          project = args[i + 1]
          i = i + 1
        }
      _ => ()
    }
    i = i + 1
  }
  if target == "auto" {
    target = auto_target()
  }
  let manifest = match Manifest::from_dir(project) {
    Some(m) => m
    None => Manifest::default()
  }
  let home = home_dir()
  let root = framework_root()
  let so_lib_name = "libime_mbt_" +
    manifest.id.replace_all(old="-", new="_") +
    ".so"
  println(
    "ime install — \{manifest.name} (target=\{target}, dry-run=\{dry_run})",
  )
  if dry_run {
    match target {
      "fcitx5" | "linux" => {
        println("  plan: moon build --target native --release")
        println(
          "  plan: cmake -S \{root}/platforms/linux-fcitx5 -B \{project}/build/fcitx5 -DIME_MBT_ROOT=\{root} -DIME_MBT_PROJECT=\{project}",
        )
        println("  plan: cmake --build \{project}/build/fcitx5")
        println(
          "  plan: install addon config to \{home}/.local/share/fcitx5/addon/\{manifest.id}.conf",
        )
        println(
          "  plan: install input method config to \{home}/.local/share/fcitx5/inputmethod/\{manifest.id}.conf",
        )
        println(
          "  plan: install library to \{home}/.local/lib/fcitx5/\{so_lib_name}",
        )
      }
      "ibus" => {
        println("  plan: moon build --target native --release")
        println(
          "  plan: write \{home}/.local/share/ibus/component/\{manifest.id}.xml",
        )
        println(
          "  plan: install ime-mbt-\{manifest.id} into \{home}/.local/bin",
        )
      }
      "wayland" => {
        println("  plan: moon build --target native --release")
        println(
          "  plan: install Wayland daemon into \{home}/.local/bin/ime-mbt-\{manifest.id}",
        )
        println(
          "  plan: run on Sway/Hyprland/KDE with zwp_input_method_v2 support",
        )
      }
      "macos" => {
        println("  plan: moon build --target native --release")
        println(
          "  plan: \{root}/platforms/macos-imk/build.sh with IME_MBT_PROJECT=\{project}",
        )
        println(
          "  plan: copy \{manifest.name}.app to \{home}/Library/Input Methods/",
        )
      }
      "windows" => {
        println("  plan: moon build --target native --release")
        println(
          "  plan: cmake -S \{root}/platforms/windows-tsf -B \{project}/build/windows-tsf",
        )
        println("  plan: install TSF DLL and run install.ps1 as administrator")
      }
      _ => {
        println("  error: unknown target \{target}")
        return 2
      }
    }
    println("dry-run complete; nothing was modified")
    return 0
  }
  let build = run_command_in(project, "moon build --target native --release")
  if build != 0 {
    println("error: moon build failed with exit code \{build}")
    return 1
  }
  match target {
    "fcitx5" | "linux" => {
      let build_dir = path_join(project, "build/fcitx5")
      let cmd = "cmake -S " +
        shell_quote(path_join(root, "platforms/linux-fcitx5")) +
        " -B " +
        shell_quote(build_dir) +
        " -DIME_MBT_ROOT=" +
        shell_quote(root) +
        " -DIME_MBT_PROJECT=" +
        shell_quote(project) +
        " -DIME_MBT_ID=" +
        shell_quote(manifest.id) +
        " -DIME_MBT_WORKER_CMD=" +
        shell_quote(manifest.worker_cmd) +
        " && cmake --build " +
        shell_quote(build_dir)
      if run_command(cmd) != 0 {
        println(
          "error: Fcitx5 addon build failed (install libfcitx5core-dev and cmake)",
        )
        return 1
      }
      let addon_dir = path_join(home, ".local/share/fcitx5/addon")
      let inputmethod_dir = path_join(home, ".local/share/fcitx5/inputmethod")
      let lib_dir = path_join(home, ".local/lib/fcitx5")
      ignore(ensure_dir(addon_dir))
      ignore(ensure_dir(inputmethod_dir))
      ignore(ensure_dir(lib_dir))
      let conf_path = path_join(addon_dir, manifest.id + ".conf")
      if !write_text(conf_path, fcitx5_addon_conf(manifest)) {
        println("error: cannot write \{conf_path}")
        return 1
      }
      let im_conf_path = path_join(inputmethod_dir, manifest.id + ".conf")
      if !write_text(im_conf_path, fcitx5_inputmethod_conf(manifest)) {
        println("error: cannot write \{im_conf_path}")
        return 1
      }
      let so_name = so_lib_name
      let so_src = path_join(build_dir, so_name)
      if file_exists(so_src) {
        ignore(copy_file(so_src, path_join(lib_dir, so_name)))
      } else {
        println(
          "note: built addon library not found at \{so_src}; copy it manually if needed",
        )
      }
      println("Installed Fcitx5 addon: \{conf_path}")
      println("Installed Fcitx5 input method: \{im_conf_path}")
    }
    "ibus" => {
      let dir = path_join(home, ".local/share/ibus/component")
      ignore(ensure_dir(dir))
      let path = path_join(dir, manifest.id + ".xml")
      if !write_text(path, ibus_component_xml(manifest)) {
        println("error: cannot write \{path}")
        return 1
      }
      println("Installed IBus component: \{path}")
      println(
        "Run `ibus restart` and add \{manifest.name} in IBus preferences.",
      )
    }
    "wayland" => {
      let dir = path_join(home, ".local/bin")
      ignore(ensure_dir(dir))
      let candidates = [
        path_join(
          root, "_build/native/release/build/platform/wayland/wayland.exe",
        ),
        path_join(
          root, "_build/native/release/build/platform/wayland/wayland.exe",
        ),
      ]
      let mut copied = false
      for src in candidates {
        if !copied && file_exists(src) {
          ignore(copy_file(src, path_join(dir, "ime-mbt-" + manifest.id)))
          copied = true
        }
      }
      if copied {
        let installed_path = path_join(dir, "ime-mbt-" + manifest.id)
        println("Installed Wayland daemon to " + installed_path)
      } else {
        println(
          "note: Wayland daemon binary not found; build src/platform/wayland and copy it to \{dir}",
        )
      }
    }
    "macos" => {
      let script = path_join(root, "platforms/macos-imk/build.sh")
      let cmd = "IME_MBT_ROOT=" +
        shell_quote(root) +
        " IME_MBT_PROJECT=" +
        shell_quote(project) +
        " sh " +
        shell_quote(script)
      if run_command(cmd) != 0 {
        println("error: macOS IMK build failed")
        return 1
      }
      let app_src = path_join(
        project,
        "build/macos-imk/" + manifest.name + ".app",
      )
      let dest_dir = path_join(home, "Library/Input Methods")
      ignore(ensure_dir(dest_dir))
      if dir_exists(app_src) {
        let cmd2 = "rm -rf " +
          shell_quote(path_join(dest_dir, manifest.name + ".app")) +
          " && cp -R " +
          shell_quote(app_src) +
          " " +
          shell_quote(dest_dir)
        if run_command(cmd2) != 0 {
          println("error: failed to copy .app bundle")
          return 1
        }
        println("Installed \{manifest.name}.app to \{dest_dir}")
        println(
          "Add it in System Settings → Keyboard → Input Sources, then log out/in if needed.",
        )
      } else {
        println(
          "note: built .app not found at \{app_src}; build it with \{script} first",
        )
      }
    }
    "windows" => {
      let build_dir = path_join(project, "build/windows-tsf")
      let cmd = "cmake -S " +
        shell_quote(path_join(root, "platforms/windows-tsf")) +
        " -B " +
        shell_quote(build_dir) +
        " -DIME_MBT_ROOT=" +
        shell_quote(root) +
        " -DIME_MBT_PROJECT=" +
        shell_quote(project) +
        " -DIME_MBT_WORKER_CMD=" +
        shell_quote(manifest.worker_cmd) +
        " && cmake --build " +
        shell_quote(build_dir) +
        " --config Release"
      if run_command(cmd) != 0 {
        println("error: Windows TSF build failed (use MSVC or clang-cl)")
        return 1
      }
      println(
        "Built TSF DLL in \{build_dir}; run install.ps1 as administrator to register it.",
      )
    }
    _ => {
      println("error: unknown target \{target}")
      return 2
    }
  }
  0
}
