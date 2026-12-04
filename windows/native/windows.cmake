set(WIN "${AM_ROOT}/windows/native")
set(SKIA_LIB_DIR "${SKIA}/win-x64")
# AM_FREETYPE_FILES not defined - Windows uses DirectWrite via SkFontMgr_New_DirectWrite()
# Static CRT (/MT) everywhere: FFamp is prebuilt with clang-cl /MT, Skia and the
# codec libs reference no dynamic CRT imports, so one flavor avoids LNK4098 and
# keeps heap ownership consistent inside amdesktop.dll.
set(CMAKE_MSVC_RUNTIME_LIBRARY MultiThreaded)
# amdesktop was created before this file is included, so the init variable no
# longer applies - set the target property directly.
set_property(TARGET amdesktop PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")

# D3D12/WGL GPU backend instead of Vulkan
target_sources(amdesktop PRIVATE
    "${AM_ROOT}/pc/native/gpu.cpp"
    "${AM_ROOT}/pc/native/gpu_d3d12.cpp"
    "${AM_ROOT}/pc/native/gpu_wgl.cpp"
    "${WIN}/file_dialog_win.cpp"
)

target_compile_definitions(amdesktop PRIVATE 
    _USE_MATH_DEFINES 
    NOMINMAX 
    WIN32_LEAN_AND_MEAN
    AM_DESKTOP
)

target_compile_options(amdesktop PRIVATE /w /GR- /EHs-c- /utf-8 /O2 /arch:AVX2 /favor:AMD64)

# D3D12 and OpenGL includes - no Vulkan
target_include_directories(amdesktop PRIVATE
    "${WIN}/compat"
    "${SKIA}"
    "${SKIA}/third_party/externals/d3d12allocator/src"
    "$ENV{JAVA_HOME}/include/win32"
)

# Skia prebuilt libraries
file(GLOB SKIA_WIN_LIBS "${SKIA_LIB_DIR}/*.lib")
set(SKIA_LIB_PATH "${SKIA_LIB_DIR}")
target_link_directories(amdesktop PRIVATE ${SKIA_LIB_PATH})
target_link_libraries(amdesktop PRIVATE 
    ${SKIA_WIN_LIBS} 
    dwrite d2d1 dxgi d3d11 d3d12 d3dcompiler opengl32 gdi32 
    windowscodecs ole32 oleaut32 uuid usp10 user32 advapi32 shell32 shlwapi dwmapi
)

include("${AM_ROOT}/pc/native/ffamp.cmake")
set_source_files_properties("${AM_ROOT}/pc/native/video_ffamp.cpp" "${AM_ROOT}/pc/native/media_ffamp.cpp" PROPERTIES COMPILE_OPTIONS /EHsc)

# Add Media Foundation libs for FFamp
target_link_libraries(amdesktop PRIVATE 
    mfplat mfreadwrite mfuuid strmiids dsound
)

target_sources(amdesktop PRIVATE "${WIN}/window_theme_win.cpp")
target_link_libraries(amdesktop PRIVATE dwmapi)