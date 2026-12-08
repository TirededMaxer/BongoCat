if(WIN32)
  enable_language(RC)
  target_sources(bongo_cat_runtime PRIVATE
    src/platform/windows/windows.c
    src/platform/windows/windows_menu.c
    src/platform/windows/windows_directory.c
    src/platform/windows/windows_package.c
    src/platform/windows/windows_startup.c
    src/platform/windows/windows_borderless.c
    src/platform/windows/windows_capture.c
    src/platform/windows/windows_pointer.c
    src/platform/windows/windows_dialog.c
    src/platform/windows/windows_direct_input.c
    src/platform/windows/windows_input.c
    src/platform/windows/windows_popup.c
    src/platform/windows/windows_layered.c
    src/platform/windows/windows_layered_state.c
    src/platform/windows/windows_opacity.c
    src/platform/windows/windows_tray.c
    src/platform/windows/windows_assets.c
    src/platform/windows/windows_diagnostics.c
    src/platform/windows/windows_capture_probe.c)
  target_include_directories(bongo_cat_runtime PRIVATE
    src/platform/windows)
  target_link_libraries(bongo_cat_runtime PRIVATE
    dinput8 dxguid dwmapi ole32 shell32 user32 uuid windowscodecs advapi32)
elseif(APPLE)
  enable_language(OBJC)
  enable_language(Swift)
  # Only the settings library contains Swift sources. Archive the native runtime
  # and link native consumers with their C/C++ drivers.
  set(CMAKE_Swift_LINKER_PREFERENCE_PROPAGATES OFF)
  execute_process(COMMAND "${CMAKE_Swift_COMPILER}" -print-target-info
    OUTPUT_VARIABLE swift_target_info COMMAND_ERROR_IS_FATAL ANY)
  string(JSON swift_libraries GET "${swift_target_info}" paths runtimeResourcePath)
  target_link_directories(bongo_cat_runtime INTERFACE "${swift_libraries}/macosx")

  target_link_options(bongo_cat_runtime INTERFACE
    "LINKER:-rpath,/usr/lib/swift" "LINKER:-rpath,@executable_path/../Frameworks")
  set(settings_dir "${CMAKE_CURRENT_SOURCE_DIR}/src/platform/macos/settings")
  add_library(bongo_cat_settings STATIC
    "${settings_dir}/SettingsWindow.swift" "${settings_dir}/SettingsView.swift"
    "${settings_dir}/ModelSettings.swift" "${settings_dir}/PreferenceRows.swift"
    "${settings_dir}/SettingsControls.swift")
  set_target_properties(bongo_cat_settings PROPERTIES Swift_LANGUAGE_VERSION 5)
  target_compile_options(bongo_cat_settings PRIVATE
    -import-objc-header "${settings_dir}/SettingsBridge.h")
  target_sources(bongo_cat_runtime PRIVATE
    "${settings_dir}/SettingsBackend.m" "${settings_dir}/SettingsLifecycle.m")
  target_link_libraries(bongo_cat_runtime PUBLIC bongo_cat_settings
    "-framework SwiftUI" "-framework QuartzCore")
  target_sources(bongo_cat_runtime PRIVATE
    src/platform/macos/macos.m
    src/platform/macos/macos_preferences.m
    src/platform/macos/macos_input.m
    src/platform/macos/macos_keys.m
    src/platform/macos/macos_menu.m
    src/platform/macos/macos_tray.m)
  target_link_libraries(bongo_cat_runtime PRIVATE "-framework Cocoa"
    "-framework ApplicationServices")
else()
  find_package(X11 REQUIRED)
  if(NOT TARGET X11::Xi OR NOT TARGET X11::Xfixes)
    message(FATAL_ERROR
      "Linux native build requires XInput2 and Xfixes development packages")
  endif()
  target_sources(bongo_cat_runtime PRIVATE
    src/platform/linux/linux.c
    src/platform/linux/linux_menu.c
    src/platform/linux/linux_x11.c)
  target_link_libraries(bongo_cat_runtime PRIVATE
    X11::X11 X11::Xi X11::Xfixes m)
  target_link_libraries(bongo_cat_core PRIVATE m)
endif()
