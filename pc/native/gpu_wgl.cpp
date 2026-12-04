// Copyright (c) 2024 The AbsentMotion Authors
// Use of this source code is governed by a BSD-style license found in LICENSE.
#pragma once

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include "gpu.h"

#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>

#include "include/core/SkRefCnt.h"
#include "include/gpu/ganesh/GrDirectContext.h"
#include "include/gpu/ganesh/gl/GrGLDirectContext.h"
#include "include/gpu/ganesh/gl/GrGLInterface.h"

#include <windows.h>
#include <GL/gl.h>

// WGL types not in all headers
typedef HGLRC (WINAPI* PFNWGLEGLCREATECONTEXTATTRIBS)(HDC, HGLRC, const int*);

// WGL extension constants
#ifndef WGL_CONTEXT_MAJOR_VERSION_ARB
#define WGL_CONTEXT_MAJOR_VERSION_ARB 0x2091
#define WGL_CONTEXT_MINOR_VERSION_ARB 0x2092
#define WGL_CONTEXT_FLAGS_ARB 0x2094
#define WGL_CONTEXT_FORWARD_COMPATIBLE_BIT_ARB 0x0001
#define WGL_CONTEXT_CORE_PROFILE_BIT_ARB 0x00000001
#define WGL_CONTEXT_PROFILE_MASK_ARB 0x9126
#endif

// WGL function pointers
static PFNWGLEGLCREATECONTEXTATTRIBS wglCreateContextAttribsARB = nullptr;

struct WGLGpu : DesktopGpu {
    WGLGpu() : fHwnd(nullptr), fDC(nullptr), fGLContext(nullptr), fContext(nullptr) {}

    ~WGLGpu() override { reset(); }

    GrDirectContext* context() override { return fContext.get(); }

    bool init() {
        // Load WGL extensions
        LoadWGLExtensions();

        // Create a hidden window for WGL context
        fHwnd = CreateHiddenWindow();
        if (!fHwnd) return false;

        fDC = GetDC(fHwnd);
        if (!fDC) return false;

        // Set up pixel format with RGBA 8
        PIXELFORMATDESCRIPTOR pfd = {
            sizeof(PIXELFORMATDESCRIPTOR), 1,
            PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER,
            PFD_TYPE_RGBA, 32, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
            24, 8, 0, PFD_MAIN_PLANE, 0, 0, 0, 0
        };

        int pixelFormat = ChoosePixelFormat(fDC, &pfd);
        if (!pixelFormat) return false;

        if (!SetPixelFormat(fDC, pixelFormat, &pfd)) return false;

        // Create legacy OpenGL context first
        HGLRC tempContext = wglCreateContext(fDC);
        if (!tempContext) return false;

        if (!wglMakeCurrent(fDC, tempContext)) {
            wglDeleteContext(tempContext);
            return false;
        }

        // Try to create modern core profile context
        HGLRC coreContext = nullptr;
        const int attribs[] = {
            WGL_CONTEXT_MAJOR_VERSION_ARB, 4,
            WGL_CONTEXT_MINOR_VERSION_ARB, 6,
            WGL_CONTEXT_FLAGS_ARB, WGL_CONTEXT_FORWARD_COMPATIBLE_BIT_ARB,
            WGL_CONTEXT_PROFILE_MASK_ARB, WGL_CONTEXT_CORE_PROFILE_BIT_ARB,
            0
        };
        if (wglCreateContextAttribsARB) {
            coreContext = wglCreateContextAttribsARB(fDC, tempContext, attribs);
        }

        if (coreContext) {
            wglMakeCurrent(fDC, coreContext);
            wglDeleteContext(tempContext);
            fGLContext = coreContext;
        } else {
            fGLContext = tempContext;
        }

        // Create GrGLInterface using WGL
        sk_sp<const GrGLInterface> interface(GrGLMakeNativeInterface());
        if (!interface) return false;

        // Configure GrDirectContext
        GrContextOptions options;

        fContext = GrDirectContexts::MakeGL(std::move(interface), options);
        return fContext != nullptr;
    }

    void reset() {
        if (fContext) {
            fContext->abandonContext();
            fContext.reset();
        }
        if (fGLContext) {
            wglMakeCurrent(nullptr, nullptr);
            wglDeleteContext(fGLContext);
        }
        if (fDC) {
            ReleaseDC(fHwnd, fDC);
        }
        if (fHwnd) {
            DestroyWindow(fHwnd);
        }
    }

private:
    bool LoadWGLExtensions() {
        // WGL_ARB_create_context is needed for core profile
        wglCreateContextAttribsARB = (PFNWGLEGLCREATECONTEXTATTRIBS)wglGetProcAddress("wglCreateContextAttribsARB");
        return true;
    }

    static HWND CreateHiddenWindow() {
        static const char CLASS_NAME[] = "AbsentMotionHiddenWindowClass";
        static bool registered = false;

        if (!registered) {
            WNDCLASSA wc = {};
            wc.lpfnWndProc = DefWindowProcA;
            wc.hInstance = GetModuleHandleA(nullptr);
            wc.lpszClassName = CLASS_NAME;
            RegisterClassA(&wc);
            registered = true;
        }

        return CreateWindowExA(0, CLASS_NAME, "Hidden", WS_OVERLAPPEDWINDOW,
                               0, 0, 1, 1, nullptr, nullptr, GetModuleHandleA(nullptr), nullptr);
    }

    HWND fHwnd;
    HDC fDC;
    HGLRC fGLContext;
    sk_sp<GrDirectContext> fContext;
};

std::unique_ptr<DesktopGpu> CreateDesktopGpuWGL() {
    auto gpu = std::make_unique<WGLGpu>();
    if (!gpu->init()) return nullptr;
    return gpu;
}